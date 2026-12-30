{ den, ... }:
{
  den.aspects.lemonades = {
    includes = with den.aspects; [
      base
      phone
      desktop
      agy
      security-workstation
      oci-base
      gluetun
      teldrive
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
    };
  };
}
