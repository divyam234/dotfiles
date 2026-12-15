{ den, ... }:
{
  den.aspects.portals = {
    nixos =
      { lib, pkgs, ... }:
      {
        xdg.portal = {
          enable = true;
          xdgOpenUsePortal = true;
          config = {
            niri = {
              "org.freedesktop.impl.portal.FileChooser" = lib.mkForce [
                "luciole"
                "gtk"
              ];
              "org.freedesktop.impl.portal.Access" = [ "gtk" ];
              "org.freedesktop.impl.portal.Notification" = [ "gtk" ];
              "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
            };
            umbriel = {
              default = [
                "umbriel"
                "gtk"
              ];
              "org.freedesktop.impl.portal.FileChooser" = [
                "luciole"
                "gtk"
              ];
              "org.freedesktop.impl.portal.ScreenCast" = [ "umbriel" ];
              "org.freedesktop.impl.portal.Screenshot" = [ "umbriel" ];
              "org.freedesktop.impl.portal.InputCapture" = [ "umbriel" ];
              "org.freedesktop.impl.portal.GlobalShortcuts" = [ "umbriel" ];
              "org.freedesktop.impl.portal.Access" = [ "gtk" ];
              "org.freedesktop.impl.portal.Notification" = [ "gtk" ];
              "org.freedesktop.impl.portal.Secret" = [ "gnome-keyring" ];
            };
          };
          extraPortals = [
            pkgs.luciole
            pkgs.xdg-desktop-portal-gtk
          ];
        };
      };
  };
}
