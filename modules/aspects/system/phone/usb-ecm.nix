{
  den,
  ...
}:
{
  # USB ECM networking over the gadget port, for SSH without Wi-Fi.
  den.aspects.phone-usb.nixos =
    { config, pkgs, ... }:
    let
      host = config.networking.hostName;
      usbEcmStopOnUdcRemove = pkgs.writeShellScript "usb-ecm-stop-on-udc-remove" ''
        if ${pkgs.systemd}/bin/systemctl is-active --quiet usb-ecm.service; then
          exec ${pkgs.systemd}/bin/systemctl --no-block stop usb-ecm.service
        fi
      '';
    in
    {
      networking.networkmanager.unmanaged = [ "interface-name:usb*" ];
      # Allow DHCP requests from the attached host on any USB ECM gadget interface.
      networking.firewall.extraInputRules = ''
        iifname "usb*" udp dport 67 accept
      '';

      # Start in device mode and stop when the UDC disappears (e.g. live switch to host mode).
      services.udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="udc", TAG+="systemd", ENV{SYSTEMD_WANTS}+="usb-ecm.service"
        ACTION=="remove", SUBSYSTEM=="udc", RUN+="${usbEcmStopOnUdcRemove}"
      '';
      systemd.services.usb-ecm = {
        description = "USB ECM networking for SSH";
        wantedBy = [ "multi-user.target" ];
        wants = [ "usb-ecm-dhcp.service" ];
        after = [
          "systemd-udev-trigger.service"
          "sys-kernel-config.mount"
        ];
        path = with pkgs; [
          coreutils
          iproute2
          util-linux
        ];
        serviceConfig = {
          # Host mode is normal when docked; skip without marking the unit failed.
          ExecCondition = pkgs.writeShellScript "usb-ecm-device-mode" ''
            for role in /sys/class/usb_role/*/role; do
              [ -r "$role" ] || continue
              if IFS= read -r data_role < "$role" && [ "$data_role" = host ]; then
                exit 1
              fi
            done
            exit 0
          '';
          Type = "oneshot";
          RemainAfterExit = true;
          Restart = "on-failure";
          RestartSec = "5s";
        };
        script = ''
          set -eu

          if ! mountpoint -q /sys/kernel/config; then
            mount -t configfs -o nosuid,nodev,noexec configfs /sys/kernel/config
          fi

          # A missing UDC is transient during boot: let systemd retry.
          udc=""
          for candidate in /sys/class/udc/*; do
            [ -e "$candidate" ] || continue
            udc="''${candidate##*/}"
            break
          done
          if [ -z "$udc" ]; then
            echo "${host} USB device controller not available yet" >&2
            exit 1
          fi

          gadget=/sys/kernel/config/usb_gadget/nixos_ecm
          mkdir -p "$gadget"
          bound_udc=""
          if [ -r "$gadget/UDC" ]; then
            IFS= read -r bound_udc < "$gadget/UDC" || true
          fi
          if [ -z "$bound_udc" ]; then
            printf '%s\n' 0x18d1 > "$gadget/idVendor"
            printf '%s\n' 0xd001 > "$gadget/idProduct"
            mkdir -p "$gadget/strings/0x409"
            printf '%s\n' "${host}" > "$gadget/strings/0x409/manufacturer"
            printf '%s\n' "${host} NixOS USB networking" > "$gadget/strings/0x409/product"
            printf '%s\n' "${host}-nixos" > "$gadget/strings/0x409/serialnumber"

            mkdir -p "$gadget/functions/ecm.usb0"
            # Keep the kernel's default usb%d name. Rewriting ifname on a
            # reused, linked ECM function fails with EBUSY even while the UDC
            # is unbound.
            mkdir -p "$gadget/configs/c.1/strings/0x409"
            printf '%s\n' 'USB ECM SSH' > "$gadget/configs/c.1/strings/0x409/configuration"
            if [ ! -L "$gadget/configs/c.1/ecm.usb0" ]; then
              ln -s "$gadget/functions/ecm.usb0" "$gadget/configs/c.1/ecm.usb0"
            fi
          fi

          # The ECM netdev is registered when the gadget binds to its UDC.
          # Configure IP only after binding, when usb%d has become usb0 (usbN).
          if [ -z "$bound_udc" ]; then
            printf '%s\n' "$udc" > "$gadget/UDC"
          fi

          # DWC3 can remain halted after gadget rebinding. Reinitialize only
          # the data controller; leave the Type-C power role untouched.
          role=/sys/class/usb_role/"$udc"-role-switch/role
          if [ -r "$role" ]; then
            IFS= read -r data_role < "$role"
            IFS= read -r state < "/sys/class/udc/$udc/state"
            if [ "$data_role" = device ] && [ "$state" != configured ]; then
              printf '%s\n' none > "$role"
              printf '%s\n' device > "$role"
            fi
          fi

          iface=""
          IFS= read -r iface < "$gadget/functions/ecm.usb0/ifname" || true
          case "$iface" in
            usb[0-9]*) ;;
            *)
              echo "Invalid or unavailable USB ECM interface: $iface" >&2
              exit 1
              ;;
          esac
          ip address replace 172.16.42.1/24 dev "$iface"
          ip link set dev "$iface" up
          echo "${host} USB ECM: $iface at 172.16.42.1/24; SSH 2222 (keys)"
        '';
        preStop = ''
          gadget=/sys/kernel/config/usb_gadget/nixos_ecm
          if [ -r "$gadget/UDC" ]; then
            IFS= read -r bound_udc < "$gadget/UDC" || true
            if [ -n "$bound_udc" ]; then
              printf '%s\n' "" > "$gadget/UDC" || true
            fi
          fi
        '';
      };

      # Serve DHCPv4 on the USB ECM link without advertising a default route or DNS.
      systemd.services.usb-ecm-dhcp = {
        description = "DHCP server for USB ECM gadget link";
        after = [ "usb-ecm.service" ];
        requisite = [ "usb-ecm.service" ];
        partOf = [ "usb-ecm.service" ];
        serviceConfig = {
          Type = "simple";
          Restart = "on-failure";
          RestartSec = "5s";
          ExecStart = pkgs.writeShellScript "usb-ecm-dhcp" ''
            set -eu
            iface=""
            if [ -r /sys/kernel/config/usb_gadget/nixos_ecm/functions/ecm.usb0/ifname ]; then
              IFS= read -r iface < /sys/kernel/config/usb_gadget/nixos_ecm/functions/ecm.usb0/ifname || true
            fi
            case "$iface" in
              usb[0-9]*) ;;
              *)
                echo "Invalid or unavailable USB ECM interface: $iface" >&2
                exit 1
                ;;
            esac
            exec ${pkgs.dnsmasq}/bin/dnsmasq \
              --keep-in-foreground \
              --log-facility=- \
              --port=0 \
              --bind-interfaces \
              --interface="$iface" \
              --except-interface=lo \
              --dhcp-range=172.16.42.2,172.16.42.10,255.255.255.0,12h \
              --dhcp-option=3 \
              --dhcp-option=6 \
              --dhcp-leasefile=/run/usb-ecm-dhcp.leases \
              --pid-file=
          '';
        };
      };
    };
}
