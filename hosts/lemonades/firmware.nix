{
  config,
  lib,
  pkgs,
  ...
}:
let
  # /run survives the systemd initrd switch-root. Keep partition firmware out of
  # the Nix store and never mount Android partitions writable.
  root = "/run/lemonades-firmware";
  # Fetch only the generic boot-time blobs, not the full linux-firmware package.
  # Stock partitions override Wi-Fi/Bluetooth firmware after staging.
  firmwareTag = "20261124";
  fetchBlob =
    path: sha256:
    pkgs.fetchurl {
      name = builtins.baseNameOf path;
      url = "https://gitlab.com/kernel-firmware/linux-firmware/-/raw/${firmwareTag}/${path}";
      inherit sha256;
    };
  blobs = {
    "ath11k/QCA6390/hw2.0/amss.bin" =
      fetchBlob "ath11k/QCA6390/hw2.0/amss.bin" "8ab2a06422e3989012df423bb6a156fde2c3feb4cd5db4c5d3588f674dc872ff";
    "ath11k/QCA6390/hw2.0/m3.bin" =
      fetchBlob "ath11k/QCA6390/hw2.0/m3.bin" "1921d25edb52f90a7a0acc7275861e14399f904d579aae9f7ab1c4d28533fad6";
    "ath11k/QCA6390/hw2.0/board-2.bin" =
      fetchBlob "ath11k/QCA6390/hw2.0/board-2.bin" "4aa9f0fe15e9e2b6f9bb13b7187ed8ce035d9d46fb65fac5d5eba2c4e7edc091";
    "qcom/a650_gmu.bin" =
      fetchBlob "qcom/a650_gmu.bin" "df79fa8482fcc7587bb239b9c9e2b24bce4729893b990fe3f82b30da8175b01c";
    "qcom/a650_sqe.fw" =
      fetchBlob "qcom/a650_sqe.fw" "c863ceac3a823af215205d7803776bfdc68098c2c2a5d2fd05b4aa77cd336b4b";
    "qca/htbtfw20.tlv" =
      fetchBlob "qca/htbtfw20.tlv" "3fbe07f93d170b1483c1c7f71bdfd6c98862281bfc10898b8cd537b700f688ec";
    "qca/htnv20.bin" =
      fetchBlob "qca/htnv20.bin" "a4c0cbafc102998805679a2947aa82dd3b0abf1a1c0b372f1630b8ea327e2e8a";
  };
  genericFirmware = pkgs.runCommand "lemonades-generic-firmware" { } (
    lib.concatStrings (
      lib.mapAttrsToList (path: blob: ''
        install -Dm644 ${blob} "$out/lib/firmware/${path}"
      '') blobs
    )
  );
  # The generic SM8250 ZAP blob fails authentication on OnePlus devices.
  gpuFirmware = pkgs.runCommand "lemonades-gpu-firmware" { } ''
    install -Dm644 ${./firmware/a650_zap.mbn} \
      "$out/lib/firmware/qcom/sm8250/a650_zap.mbn"
  '';
  stage = ''
    set -eu
    slot=a
    for arg in $(cat /proc/cmdline); do
      case "$arg" in
        androidboot.slot_suffix=_a|androidboot.slot_suffix=_b) slot="${"$"}{arg##*_}" ;;
        androidboot.slot=a|androidboot.slot=b) slot="${"$"}{arg##*=}" ;;
      esac
    done
    mkdir -p ${root}/qcom/sm8250/OnePlus/kebab ${root}/qcom/sm8250/slpi ${root}/qca ${root}/ath11k/QCA6390/hw2.0
    for part in modem bluetooth dsp; do
      dev="/dev/disk/by-partlabel/''${part}_$slot"
      target="/run/lemonades-stock/$part"
      for _ in $(seq 1 15); do
        test -b "$dev" && break
        sleep 1
      done
      test -b "$dev" || { echo "Missing $dev" >&2; exit 1; }
      mkdir -p "$target"
      if ! mountpoint -q "$target"; then
        case "$part" in
          dsp) mount -t ext4 -o ro,noload,nosuid,nodev,noexec "$dev" "$target" ;;
          *) mount -t vfat -o ro,nosuid,nodev,noexec "$dev" "$target" ;;
        esac
      fi
      test "$(findmnt -n -o MAJ:MIN --target "$target")" = "$(lsblk -dn -o MAJ:MIN "$dev")"
      case ",$(findmnt -n -o OPTIONS --target "$target")," in
        *,ro,*) ;;
        *) echo "Refusing writable firmware mount: $target" >&2; exit 1 ;;
      esac
    done
    modem=/run/lemonades-stock/modem/image
    bluetooth=/run/lemonades-stock/bluetooth/image
    link_files() {
      dest=$1
      shift
      for source in "$@"; do
        test -f "$source" || { echo "Missing firmware: $source" >&2; exit 1; }
        ln -sfn "$source" "$dest/''${source##*/}"
      done
    }
    link_files ${root}/qcom/sm8250/OnePlus "$modem"/adsp.* "$modem"/cdsp.* "$modem"/adspr.jsn "$modem"/adspua.jsn "$modem"/cdspr.jsn
    link_files ${root}/qcom/sm8250/OnePlus/kebab "$modem"/venus.*
    link_files ${root}/qcom/sm8250/slpi "$modem"/slpi.* "$modem"/slpir.jsn "$modem"/slpius.jsn
    link_files ${root}/qca "$bluetooth"/htbtfw*.tlv "$bluetooth"/htnv*.bin
    test -f "$modem/qca6390/amss20.bin"
    ln -sfn "$modem/qca6390/amss20.bin" ${root}/ath11k/QCA6390/hw2.0/amss.bin
    link_files ${root}/ath11k/QCA6390/hw2.0 "$modem"/qca6390/m3.bin
    echo ${root} > /sys/module/firmware_class/parameters/path
  '';
in
{
  hardware.firmware = [
    (lib.hiPrio gpuFirmware)
    genericFirmware
    pkgs.wireless-regdb
  ];
  hardware.firmwareCompression = "none";
  boot = {
    kernelParams = [ "firmware_class.path=${root}" ];
    initrd = {
      availableKernelModules = [
        "vfat"
        "nls_cp437"
        "nls_iso8859-1"
      ];
      extraFirmwarePaths = [
        "ath11k/QCA6390/hw2.0/amss.bin"
        "ath11k/QCA6390/hw2.0/m3.bin"
        "ath11k/QCA6390/hw2.0/board-2.bin"
        "qcom/a650_gmu.bin"
        "qcom/a650_sqe.fw"
        "qcom/sm8250/a650_zap.mbn"
        "qca/htbtfw20.tlv"
        "qca/htnv20.bin"
        "regulatory.db"
        "regulatory.db.p7s"
      ];
      systemd.services.lemonades-firmware = {
        description = "Mount stock Android firmware read-only";
        wantedBy = [ "initrd.target" ];
        before = [ "initrd-switch-root.target" ];
        after = [ "systemd-udev-trigger.service" ];
        path = [
          pkgs.coreutils
          pkgs.util-linux
        ];
        serviceConfig.Type = "oneshot";
        # Keep the board calibration available across switch-root, before stage 2
        # merges the standard firmware tree. ath11k can bind during that gap.
        script = ''
          install -Dm644 /lib/firmware/ath11k/QCA6390/hw2.0/board-2.bin \
            ${root}/ath11k/QCA6390/hw2.0/board-2.bin
        ''
        + stage;
      };
    };
  };
  # NixOS activation resets the firmware search path on configuration switches.
  system.activationScripts.lemonadesFirmware = {
    deps = [ "udevd" ];
    text = ''
      if test -e ${root}/qcom/sm8250/OnePlus/adsp.mdt; then
        echo ${root} > /sys/module/firmware_class/parameters/path
      fi
    '';
  };
  # Recheck mounts after switch-root and restore the custom search path.
  systemd.services.lemonades-firmware = {
    description = "Activate read-only stock firmware";
    wantedBy = [ "multi-user.target" ];
    before = [
      "display-manager.service"
      "greetd.service"
      "NetworkManager.service"
      "bluetooth.service"
    ];
    after = [ "systemd-udev-trigger.service" ];
    path = [
      pkgs.coreutils
      pkgs.util-linux
    ];
    restartTriggers = [ config.hardware.firmware ];
    serviceConfig = {
      Type = "oneshot";
      RemainAfterExit = true;
    };
    script = stage + ''
      # Add standard firmware as a fallback without copying any blobs.
      # Only descend into directories containing stock overrides.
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
      ln -sfn /run/current-system/firmware/qcom/sm8250/a650_zap.mbn ${root}/qcom/sm8250/a650_zap.mbn
      echo ${root} > /sys/module/firmware_class/parameters/path
      # Retry devices which failed to probe before the stock firmware existed.
      for dev in /sys/bus/pci/devices/* /sys/bus/serial/devices/*; do
        test -e "$dev" || continue
        test ! -L "$dev/driver" || continue
        case "$dev" in
          */0000:01:00.0) echo "${"$"}{dev##*/}" > /sys/bus/pci/drivers_probe || true ;;
          */serial0-0) echo "${"$"}{dev##*/}" > /sys/bus/serial/drivers_probe || true ;;
        esac
      done
      for proc in /sys/class/remoteproc/remoteproc*; do
        test -r "$proc/name" || continue
        case "$(cat "$proc/name")" in
          *adsp*|*cdsp*|*slpi*)
            if test "$(cat "$proc/state")" = offline; then
              echo start > "$proc/state" || true
            fi
            ;;
        esac
      done
    '';
  };
}
