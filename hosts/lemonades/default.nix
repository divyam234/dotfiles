{ den, ... }:
{
  den.aspects.lemonades = {
    includes = [
      den.aspects.base
      den.aspects.home-manager-policy
      den.aspects.phone
      den.aspects.desktop-common
      den.aspects.phosh
    ];

    nixos =
      { lib, ... }:
      {
        imports = [
          ./hardware.nix
          ./image.nix
          ./firmware.nix
          ./audio.nix
          ./charging.nix
          ./modem.nix
        ];
        system.stateVersion = "26.05";
        hardware.bluetooth = {
          enable = true;
          powerOnBoot = true;
        };
        zramSwap.enable = true;
        hardware.graphics.enable = true;
        # Buffyboard draws directly to fbdev; it must not compete with Wayland.
        systemd.services.buffyboard.enable = false;
        services.pipewire.alsa.support32Bit = lib.mkForce false;
        users.users.bhunter.linger = true;
      };
  };
}
