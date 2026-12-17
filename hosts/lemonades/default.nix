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

    nixos = {
      imports = [
        ./hardware.nix
        ./storage.nix
        ./firmware.nix
        ./audio.nix
        ./power-profiles.nix
        ./desktop.nix
      ];

      zramSwap.algorithm = "lz4";

      systemd.services.teldrive = {
        after = [ "pgdog.service" ];
        wants = [ "pgdog.service" ];
      };
    };
  };
}
