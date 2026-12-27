{
  config,
  lib,
  pkgs,
  ...
}:
let
  # /run survives the systemd initrd switch-root. Keep Motorola partition
  # firmware out of Git and the Nix store, and never mount stock partitions
  # writable.
  root = "/run/capri-firmware";
  stockRoot = "/run/capri-stock";
  dmName = "capri-stock-vendor";
  tools = pkgs.callPackage ./firmware/build.nix { };
  # Only three small generic blobs are not on the stock partitions. Fetch just
  # those files from the pinned linux-firmware tag; never pull the whole
  # linux-firmware package (~660 MB) onto the build host or the phone.
  firmwareTag = "20261124";
  fetchBlob =
    path: sha256:
    pkgs.fetchurl {
      name = builtins.baseNameOf path;
      url = "https://gitlab.com/kernel-firmware/linux-firmware/-/raw/${firmwareTag}/${path}";
      inherit sha256;
    };
  blobs = {
    "ath10k/WCN3990/hw1.0/firmware-5.bin" =
      fetchBlob "ath10k/WCN3990/hw1.0/firmware-5.bin" "fef6539e0127579536bc977be57a90d018b83f2931fedc3a8870fbe38d6c4127";
    "qca/cmbtfw12.tlv" =
      fetchBlob "qca/cmbtfw12.tlv" "8153326b7750eb119e1d386cbe782f0fa044821f692b13a56362080ea21194a2";
    "qca/cmnv12.bin" =
      fetchBlob "qca/cmnv12.bin" "71138720716049971aefb5acdfde7e1fa4195353c6c443eab618e237c24fb0ae";
  };
  genericFirmware = pkgs.runCommand "capri-generic-firmware" { } (
    lib.concatStrings (
      lib.mapAttrsToList (path: blob: ''
        install -Dm644 ${blob} "$out/lib/firmware/${path}"
      '') blobs
    )
  );
  stage = ''
    set -eu
    slot=a
    slot_num=0
    for arg in $(cat /proc/cmdline); do
      case "$arg" in
        androidboot.slot_suffix=_a|androidboot.slot=a) slot=a; slot_num=0 ;;
        androidboot.slot_suffix=_b|androidboot.slot=b) slot=b; slot_num=1 ;;
      esac
    done

    for dev in "/dev/disk/by-partlabel/modem_$slot" /dev/disk/by-partlabel/super; do
      for _ in $(seq 1 15); do
        test -b "$dev" && break
        sleep 1
      done
      test -b "$dev" || { echo "Missing $dev" >&2; exit 1; }
    done

    modprobe dm_mod
    if [ ! -b "/dev/mapper/${dmName}" ]; then
      ${tools}/bin/capri-firmware-tools lp-table \
        /dev/disk/by-partlabel/super "vendor_$slot" "$slot_num" \
        | dmsetup create --readonly ${dmName}
    fi
    dmsetup mknodes ${dmName}
    vendor_dev="/dev/mapper/${dmName}"
    test -b "$vendor_dev" || { echo "Missing $vendor_dev" >&2; exit 1; }
    if [ "$(blockdev --getro "$vendor_dev")" != 1 ]; then
      echo "Refusing writable dm target: $vendor_dev" >&2
      exit 1
    fi

    mount_ro_ext4() {
      local dev="$1" target="$2"
      mkdir -p "$target"
      if ! mountpoint -q "$target"; then
        mount -t ext4 -o ro,noload,nosuid,nodev,noexec "$dev" "$target"
      fi
      test "$(findmnt -n -o MAJ:MIN --target "$target")" = "$(lsblk -dn -o MAJ:MIN "$dev")"
      case ",$(findmnt -n -o OPTIONS --target "$target")," in
        *,ro,*) ;;
        *) echo "Refusing writable firmware mount: $target" >&2; exit 1 ;;
      esac
    }

    mount_ro_ext4 "/dev/disk/by-partlabel/modem_$slot" "${stockRoot}/modem"
    mount_ro_ext4 "$vendor_dev" "${stockRoot}/vendor"

    modem="${stockRoot}/modem/image"
    vendor="${stockRoot}/vendor"
    mkdir -p \
      ${root}/ath10k/WCN3990/hw1.0 \
      ${root}/novatek \
      ${root}/qca \
      ${root}/qcom/motorola/capri

    link_files() {
      local dest="$1" source
      shift
      for source in "$@"; do
        test -f "$source" || { echo "Missing firmware: $source" >&2; exit 1; }
        ln -sfn "$source" "$dest/''${source##*/}"
      done
    }

    link_files ${root} \
      "$modem"/modem.mdt "$modem"/modem.b* "$modem"/modemr.jsn "$modem"/modemuw.jsn \
      "$modem"/adsp2.mdt "$modem"/adsp2.b* "$modem"/adspr.jsn "$modem"/adsps.jsn "$modem"/adspua.jsn \
      "$modem"/cdspr.jsn "$modem"/wlanmdsp.mbn "$modem"/bdwlan*
    link_files ${root}/qcom/motorola/capri "$modem"/a610_zap.*
    link_files ${root} \
      "$vendor"/firmware/aw882xx_mono.bin \
      "$vendor"/firmware/aw882xx_mono_power.bin \
      "$vendor"/firmware/aw882xx_spk_reg.bin
    test -f "$vendor/firmware/a630_sqe.fw" || { echo "Missing a630_sqe.fw" >&2; exit 1; }
    ln -sfn "$vendor/firmware/a630_sqe.fw" ${root}/qcom/a630_sqe.fw
    test -f "$vendor/firmware/djn_novatek_ts_fw.bin" || { echo "Missing djn_novatek_ts_fw.bin" >&2; exit 1; }
    ln -sfn "$vendor/firmware/djn_novatek_ts_fw.bin" ${root}/novatek/capri-djn-nt36525b.bin

    ${tools}/bin/capri-firmware-tools pack-board2 \
      "$modem/bdwlan_capri_ipa.bin" \
      ${root}/ath10k/WCN3990/hw1.0/board-2.bin

    echo ${root} > /sys/module/firmware_class/parameters/path
  '';
in
{
  hardware.firmware = [
    genericFirmware
    pkgs.wireless-regdb
  ];
  # Qualcomm userspace servers require uncompressed .jsn and firmware blobs.
  hardware.firmwareCompression = "none";

  environment.etc."wifi/WCNSS_qcom_cfg.ini".source =
    "${stockRoot}/vendor/etc/wifi/WCNSS_qcom_cfg.ini";

  boot = {
    kernelParams = [ "firmware_class.path=${root}" ];
    initrd = {
      availableKernelModules = [ "dm_mod" ];
      extraFirmwarePaths = [
        "ath10k/WCN3990/hw1.0/firmware-5.bin"
        "qca/cmbtfw12.tlv"
        "qca/cmnv12.bin"
        "regulatory.db"
        "regulatory.db.p7s"
      ];
      systemd = {
        storePaths = [
          "${tools}/bin/capri-firmware-tools"
          "${pkgs.kmod}/bin/modprobe"
          "${pkgs.lvm2.bin}/bin/dmsetup"
        ];
        services.capri-firmware = {
          description = "Mount stock Motorola firmware read-only";
          wantedBy = [ "initrd.target" ];
          before = [ "initrd-switch-root.target" ];
          after = [ "systemd-udev-trigger.service" ];
          path = [
            tools
            pkgs.coreutils
            pkgs.kmod
            pkgs.lvm2.bin
            pkgs.util-linux
          ];
          serviceConfig.Type = "oneshot";
          script = stage + ''
            if [ -e /sys/bus/spi/devices/spi2.0 ] && [ ! -L /sys/bus/spi/devices/spi2.0/driver ]; then
              echo spi2.0 > /sys/bus/spi/drivers_probe || true
            fi
          '';
        };
      };
    };
  };

  # NixOS activation resets the firmware search path on configuration switches.
  system.activationScripts.capriFirmware = {
    deps = [ "udevd" ];
    text = ''
      if test -e ${root}/modem.mdt; then
        echo ${root} > /sys/module/firmware_class/parameters/path
      fi
    '';
  };

  # Recheck mounts after switch-root, merge standard linux-firmware fallbacks,
  # and restore the custom search path before wireless/console services start.
  systemd.services.capri-firmware = {
    description = "Activate read-only stock Motorola firmware";
    wantedBy = [ "multi-user.target" ];
    before = [
      "buffyboard.service"
      "bluetooth.service"
      "NetworkManager.service"
      "capri-tqftpserv.service"
      "capri-modem-start.service"
    ];
    after = [ "systemd-udev-trigger.service" ];
    path = [
      tools
      pkgs.coreutils
      pkgs.kmod
      pkgs.lvm2.bin
      pkgs.util-linux
    ];
    restartTriggers = [ config.hardware.firmware ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = stage + ''
      merge_firmware() {
        local source="$1" target="$2" entry dest
        for entry in "$source"/*; do
          test -e "$entry" || continue
          dest="$target/''${entry##*/}"
          if test -d "$dest" && ! test -L "$dest" && test -d "$entry"; then
            merge_firmware "$entry" "$dest"
          elif ! test -e "$dest" && ! test -L "$dest"; then
            ln -s "$entry" "$dest"
          fi
        done
      }
      merge_firmware /run/current-system/firmware ${root}
      echo ${root} > /sys/module/firmware_class/parameters/path

      if [ -e /sys/bus/spi/devices/spi2.0 ] && [ ! -L /sys/bus/spi/devices/spi2.0/driver ]; then
        echo spi2.0 > /sys/bus/spi/drivers_probe || true
      fi
      for proc in /sys/class/remoteproc/remoteproc*; do
        test -r "$proc/name" || continue
        case "$(cat "$proc/name")" in
          *adsp*)
            if test "$(cat "$proc/state")" = offline; then
              echo start > "$proc/state" || true
            fi
            ;;
        esac
      done
    '';
  };
}
