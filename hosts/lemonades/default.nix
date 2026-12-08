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
      den.aspects.phosh
    ];

    nixos =
      { lib, pkgs, ... }:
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
        zramSwap = {
          enable = true;
          algorithm = "lz4";
        };
        hardware.graphics.enable = true;
        hardware.graphics.extraPackages = [ pkgs.qcom-va-driver ];

        # The driver installs an msm alias for libva auto-detection.
        environment.systemPackages = with pkgs; [
          libva-utils
          vulkan-tools
          mesa-demos
          nvtop
          v4l-utils
        ];
        # Buffyboard draws directly to fbdev; it must not compete with Wayland.
        systemd.services.buffyboard.enable = false;
        services.pipewire.alsa.support32Bit = lib.mkForce false;
        users.users.bhunter.linger = true;
      };
  };
}
