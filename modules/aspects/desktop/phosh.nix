{ den, ... }:
{
  den.aspects.phosh = { user, ... }: {
    nixos =
      { pkgs, ... }:
      {
        services.desktopManager.phosh = {
          enable = true;
          user = user.userName;
          group = "users";
          phocConfig.xwayland = "true";
        };
        # The upstream module starts a standalone tty1 service by default.
        # greetd owns the seat and launches Phosh only when selected.
        systemd.services.phosh.enable = false;
        environment.systemPackages = with pkgs; [
          phosh-mobile-settings
          calls
        ];
      };
  };
}
