{
  pkgs,
  ...
}:
let
  nvDir = "/run/capri-rmtfs/by-partlabel";
  wifi = import ./modem/wifi-tools.nix { inherit pkgs; };
  startModem = pkgs.writeShellApplication {
    name = "capri-start-wifi-modem";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.gnugrep
      pkgs.kmod
      pkgs.qrtr
    ];
    text = ''
      set -euo pipefail
      # Wait until RMTFS (14) and TFTP (4096) publish on the in-kernel QRTR
      # nameserver; QCOM_PD_MAPPER (64) binds in-kernel during rproc prepare.
      for service in 14 4096; do
        ready=0
        for _ in $(seq 1 20); do
          if qrtr-lookup "$service" | grep -Eq "^[[:space:]]*''${service}[[:space:]]"; then
            ready=1
            break
          fi
          sleep 1
        done
        if [ "$ready" != 1 ]; then
          echo "Qualcomm QRTR service $service not ready" >&2
          exit 1
        fi
      done
      modprobe qcom_q6v5_pas
      for proc in /sys/class/remoteproc/remoteproc*; do
        test -r "$proc/name" || continue
        if [ "$(cat "$proc/name")" = modem ]; then
          state="$proc/state"
          break
        fi
      done
      test -n "''${state:-}" && test -e "$state" || {
        echo "Capri modem remoteproc missing" >&2
        exit 1
      }
      case "$(cat "$state")" in
        running) ;;
        offline) echo start > "$state" ;;
        *) echo "Unexpected modem remoteproc state: $(cat "$state")" >&2; exit 1 ;;
      esac
      for _ in $(seq 1 40); do
        if [ "$(cat "$state")" = running ]; then
          modprobe ath10k_snoc
          exit 0
        fi
        sleep 1
      done
      echo "Capri modem failed to reach running state" >&2
      exit 1
    '';
  };
  # The Motorola backup partition is fsg_b, not the generic fsg.
  prepare = pkgs.writeShellApplication {
    name = "capri-prepare-readonly-modem-nv";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.util-linux
    ];
    text = ''
      set -euo pipefail
      install -d -m 0700 ${nvDir}

      for part in modemst1 modemst2 fsg_b fsc; do
        dev="/dev/disk/by-partlabel/$part"
        test -b "$dev" || {
          echo "Capri modem NV partition missing: $part" >&2
          exit 1
        }
      done

      # Runtime block-device read-only flag. Never modify on-disk GPT
      # attributes, Android persist or NV data.
      for part in modemst1 modemst2 fsg_b fsc; do
        dev="/dev/disk/by-partlabel/$part"
        blockdev --setro "$dev"
        if [ "$(blockdev --getro "$dev")" != 1 ]; then
          echo "Unable to protect $part; refusing modem startup" >&2
          exit 1
        fi
      done

      ln -sfn /dev/disk/by-partlabel/modemst1 ${nvDir}/modemst1
      ln -sfn /dev/disk/by-partlabel/modemst2 ${nvDir}/modemst2
      ln -sfn /dev/disk/by-partlabel/fsg_b ${nvDir}/fsg
      ln -sfn /dev/disk/by-partlabel/fsc ${nvDir}/fsc
    '';
  };
in
{
  config = {
    networking = {
      networkmanager.enable = true;
      modemmanager.enable = false;
      usePredictableInterfaceNames = false;
    };
    environment.systemPackages = [
      pkgs.iw
      pkgs.qrtr
    ];

    systemd.services = {
      capri-tqftpserv = {
        description = "Qualcomm firmware file server with tested Capri fallback";
        wantedBy = [ "multi-user.target" ];
        requires = [ "capri-firmware.service" ];
        after = [ "capri-firmware.service" ];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${wifi.tqftpserv}/bin/tqftpserv";
          Restart = "on-failure";
          RestartSec = "2s";
          StateDirectory = "tqftpserv";
          StateDirectoryMode = "0700";
        };
      };
      # Wi-Fi uses the modem remote processor (auto_boot=false in mainline)
      # after RMTFS and TQFTPSERV are listening; QRTR NS and PD Mapper run
      # in-kernel.
      capri-modem-start = {
        description = "Start Capri Qualcomm modem remoteproc and WCN3990 WLAN";
        wantedBy = [ "multi-user.target" ];
        requires = [
          "capri-firmware.service"
          "capri-rmtfs.service"
          "capri-tqftpserv.service"
        ];
        after = [
          "capri-firmware.service"
          "capri-rmtfs.service"
          "capri-tqftpserv.service"
        ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${startModem}/bin/capri-start-wifi-modem";
        };
      };
      # RMTFS -r reads raw NV with O_RDONLY and shadows requested writes in
      # daemon RAM. It never opens the partitions read-write.
      capri-modem-nv-readonly = {
        description = "Protect Motorola modem NV partitions from writes";
        wantedBy = [ "multi-user.target" ];
        after = [ "systemd-udev-settle.service" ];
        wants = [ "systemd-udev-settle.service" ];
        before = [ "capri-rmtfs.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = "${prepare}/bin/capri-prepare-readonly-modem-nv";
        };
      };
      capri-rmtfs = {
        description = "Capri RMTFS using read-only raw NV partitions";
        wantedBy = [ "multi-user.target" ];
        requires = [ "capri-modem-nv-readonly.service" ];
        after = [ "capri-modem-nv-readonly.service" ];
        serviceConfig = {
          Type = "simple";
          ExecStart = "${pkgs.rmtfs}/bin/rmtfs -P -r -o ${nvDir}";
          Restart = "on-failure";
          RestartSec = "3s";
          ProtectSystem = "strict";
          ProtectHome = true;
          NoNewPrivileges = true;
        };
      };
    };
  };
}
