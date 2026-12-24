{ den, ... }:
{
  den.aspects.capri = {
    includes = with den.aspects; [
      base
      server
      audio
      phone
      librespot
      oci-service
      requires-domain
    ];

    nixos = {
      imports = [
        ./hardware.nix
        ./storage.nix
        ./firmware.nix
        ./audio.nix
        ./modem-nv.nix
        ./screen-button.nix
        ./services.nix
      ];
    };
  };
}
