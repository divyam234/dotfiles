{ den, ... }:
{
  den.aspects.lemonades = {
    includes = [
      den.aspects.base
      den.aspects.home-manager-policy
      den.aspects.phone
      den.aspects.desktop-common
      den.aspects.security-workstation
      den.aspects.oci-base
      den.aspects.container-network
      den.aspects.rclone-webdav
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

      system.stateVersion = "26.05";
      zramSwap.algorithm = "lz4";
      users.users.bhunter.linger = true;
    };
  };
}
