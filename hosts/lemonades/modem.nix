{
  config,
  lib,
  pkgs,
  ...
}:
let
  base = "https://raw.githubusercontent.com/minhtritt1996/lemonades-linux/a9c2ca21283ac5d07badce379699f5000e609df7/scripts/modem";
  loader = pkgs.fetchurl {
    url = "${base}/sahara_fw_loader.py";
    hash = "sha256-4F7vk3MXEGGiKRo9OJ5KztzvFC1NEy8WqHq2Qp5QRwc=";
  };
  script = pkgs.fetchurl {
    url = "${base}/lemonades-sdx55-modem.sh";
    hash = "sha256-d9o2xTyfdv8E6cTZWsiKfNV2ddpLKFWRtE5AzHqPGzY=";
  };
  # Upstream script reads raw partitions and writes only private state copies.
  start = pkgs.writeShellApplication {
    name = "lemonades-sdx55";
    runtimeInputs = [
      pkgs.coreutils
      pkgs.python3
      pkgs.bash
    ];
    text = ''
      umask 077
      for label in mdm1m9kefs1 mdm1m9kefs2 mdm1m9kefs3; do
        test -b "/dev/disk/by-partlabel/$label" || exit 1
      done
      exec bash ${script}
    '';
  };
  loaderBin = pkgs.writeShellScript "lemonades-sahara" ''
    exec ${pkgs.python3}/bin/python3 ${loader} "$@"
  '';
in
{
  options.hardware.lemonades.modem.enable = lib.mkEnableOption "experimental SDX55M modem bring-up";
  config = lib.mkIf config.hardware.lemonades.modem.enable {
    environment.systemPackages = [
      pkgs.qrtr
      pkgs.libqmi
    ];
    systemd.services.lemonades-sdx55-modem = {
      description = "SDX55M firmware loading and EFS synchronization";
      wantedBy = [ "multi-user.target" ];
      after = [
        "systemd-udev-trigger.service"
        "lemonades-firmware.service"
      ];
      requires = [ "lemonades-firmware.service" ];
      unitConfig.ConditionPathExists = "/run/lemonades-firmware/qcom/sdx55m/sbl1.mbn";
      environment = {
        FWDIR = "/run/lemonades-firmware/qcom/sdx55m";
        LOADER = "${loaderBin}";
        STORE = "/var/lib/lemonades-sdx55/efs";
        SEED = "/run/lemonades-sdx55";
      };
      serviceConfig = {
        ExecStart = "${start}/bin/lemonades-sdx55";
        Restart = "on-failure";
        RestartSec = "10s";
        StateDirectory = "lemonades-sdx55";
        StateDirectoryMode = "0700";
        RuntimeDirectory = "lemonades-sdx55";
        RuntimeDirectoryMode = "0700";
        UMask = "0077";
      };
    };
  };
}
