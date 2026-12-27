{ pkgs, ... }:
{
  # Buffyboard draws directly to fbdev; it must not compete with Wayland.
  systemd.services.buffyboard.enable = false;

  services.displayManager.sessionPackages = [ pkgs.denial ];
  services.dbus.packages = [ pkgs.denial ];
  systemd.packages = [ pkgs.denial ];

  environment = {
    systemPackages = [ pkgs.denial ];
    etc = {
      "denial/session.conf".text = ''
        DENIAL_SHELL_PROFILE=mobile
      '';
      # Unlike the docked Niri layout, Denial keeps the phone screen on.
      "denial/outputs.conf".text = ''
        scale=DSI-1,2.0
        scale=DP-2,1.25
        scale=DP-3,1.25
      '';
    };
  };

  xdg.portal = {
    extraPortals = [ pkgs.denial ];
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
