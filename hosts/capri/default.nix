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
      teldrive-native
    ];

    nixos = {
      imports = [
        ./hardware.nix
        ./storage.nix
        ./audio.nix
        ./modem-nv.nix
        ./screen-button.nix
        ./services.nix
      ];
    };
  };
}
