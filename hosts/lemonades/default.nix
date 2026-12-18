{ den, ... }:
{
  den.aspects.lemonades = {
    includes = with den.aspects; [
      base
      phone
      desktop
      security-workstation
      oci-base
      teldrive-native
      postgres-replica
      pgdog-replica
      stash-serve
      caddy
      cloudflare-dns
    ];

    nixos =
      { lib, ... }:
      {
        imports = [
          ./hardware.nix
          ./storage.nix
          ./firmware.nix
          ./audio.nix
          ./desktop.nix
        ];

        # Stock power-profiles-daemon has no qcom-cpufreq-hw backend; lemonades
        # runs plugged in with powerManagement.cpuFreqGovernor = "performance".
        services.power-profiles-daemon.enable = lib.mkForce false;

        zramSwap.algorithm = "lz4";

        systemd.services.teldrive = {
          after = [ "pgdog.service" ];
          wants = [ "pgdog.service" ];
        };
      };
  };
}
