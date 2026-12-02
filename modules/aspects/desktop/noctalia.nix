{ den, ... }:
{
  den.aspects.noctalia = {

    homeManager =
      {
        config,
        lib,
        pkgs,
        ...
      }:
      {
        programs.noctalia = {
          enable = true;
          package = pkgs.noctalia;

          systemd.enable = false;

          settings = {
            audio.enable_sounds = false;

            brightness = {
              enable_ddcutil = true;
              monitor."HDMI-A-1".backend = "ddcutil";
            };
            bar.default = {
              background_opacity = 0.7;
              capsule = true;
              end = [
                "media"
                "tray"
                "notifications"
                "clipboard"
                "network"
                "battery"
                "bluetooth"
                "volume"
                "brightness"
                "control-center"
                "session"
              ];
              margin_ends = 20;
              padding = 12;
              scale = 1.1;
              start = [
                "launcher"
                "workspaces"
                "sysmon"
              ];
            };

            nightlight = {
              enabled = true;
              force = true;
              temperature_day = 8500;
              temperature_night = 5000;
            };

            shell = {
              polkit_agent = true;
              animation.enabled = false;
              session.grid = true;
            };
            # Theme source, palette, mode, font, and wallpaper are owned by
            # the upstream stylix noctalia target (auto-enabled).
            theme.templates = {
              enable_builtin_templates = false;
              enable_community_templates = false;
            };

            widget = {
              media = {
                hide_when_no_media = true;
                max_length = 120;
                title_scroll = "on_hover";
              };
              network.show_label = false;
              tray = {
                detached_panel = true;
                drawer = true;
              };
              workspaces = {
                show_labels = false;
                style = "focus_hint";
              };
            };
          };
        };
      };
  };
}
