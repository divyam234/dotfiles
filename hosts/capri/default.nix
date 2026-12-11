{ den, ... }:
{
  den.aspects.capri = {
    includes = [
      den.aspects.base
      den.aspects.server
      den.aspects.audio
      den.aspects.home-manager-policy
      den.aspects.phone
      den.aspects.librespot
      den.aspects.oci-service
      den.aspects.requires-domain
      den.aspects.teldrive-native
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

      system.stateVersion = "26.05";
      users.users.bhunter.linger = true;
    };
  };
}
