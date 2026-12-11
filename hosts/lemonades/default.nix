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

    nixos =
      { lib, pkgs, ... }:
      {
        imports = [
          ./hardware.nix
          ./image.nix
          ./firmware.nix
          ./audio.nix
          ./charging.nix
          ./power-profiles.nix
          ./modem.nix
        ];
        system.stateVersion = "26.05";
        hardware = {
          bluetooth = {
            enable = true;
            powerOnBoot = true;
          };
          graphics = {
            enable = true;
            extraPackages = [ pkgs.qcom-va-driver ];
          };
        };
        zramSwap = {
          enable = true;
          algorithm = "lz4";
        };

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

        # Keep Fastfetch's default modules, but omit mounted stock firmware volumes.
        environment.etc."xdg/fastfetch/config.jsonc".text = builtins.toJSON {
          modules = [
            "title"
            "separator"
            "os"
            "host"
            "kernel"
            "uptime"
            "packages"
            "shell"
            "display"
            "de"
            "wm"
            "wmtheme"
            "theme"
            "icons"
            "font"
            "cursor"
            "terminal"
            "terminalfont"
            "cpu"
            "gpu"
            "memory"
            "swap"
            {
              type = "disk";
              folders = "/";
            }
            "localip"
            "battery"
            "poweradapter"
            "locale"
            "break"
            "colors"
          ];
        };
      };
  };
}
