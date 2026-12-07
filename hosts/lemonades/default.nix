{ den, ... }:
{
  den.aspects.lemonades = {
    includes = [
      den.aspects.base
      den.aspects.home-manager-policy
      den.aspects.phone
    ];

    nixos =
      { ... }:
      {
        imports = [
          ./hardware.nix
          ./image.nix
        ];
        system.stateVersion = "26.05";
        hardware.bluetooth = {
          enable = true;
          powerOnBoot = true;
        };
        zramSwap.enable = true;
        users.users.bhunter.linger = true;
      };
  };
}
