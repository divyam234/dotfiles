{ pkgs, ... }:
let
  denial = pkgs.callPackage ./denial-package.nix { };
in
{
  # Buffyboard draws directly to fbdev; it must not compete with Wayland.
  systemd.services.buffyboard.enable = false;

  services.displayManager.sessionPackages = [ denial ];
  services.dbus.packages = [ denial ];
  systemd.packages = [ denial ];

  environment = {
    systemPackages = [ denial ];
    etc = {
      "denial/session.conf".text = ''
        DENIAL_SHELL_PROFILE=mobile
      '';
      # Unlike the docked Niri layout, Denial keeps the phone screen on.
      "denial/outputs.conf".text = ''
        scale=DSI-1,2.0
        scale=DP-1,1.25
        scale=DP-2,1.25
        scale=DP-3,1.25
      '';
    };
  };

  xdg.portal = {
    extraPortals = [ denial ];
    wlr = {
      enable = true;
      settings.screencast = {
        chooser_type = "dmenu";
        # Denial does not implement layer-shell; use Zenity rather than Slurp.
        chooser_cmd = "GDK_DEBUG=no-portals ${pkgs.zenity}/bin/zenity --list --title='Share your screen' --text='Choose a source to share' --column='Source' --width=520 --height=320";
      };
    };
  };
}
