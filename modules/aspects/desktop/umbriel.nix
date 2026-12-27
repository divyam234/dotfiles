{
  den,
  inputs,
  lib,
  ...
}:
let
  displayConfig = import ../../../lib/display-layout.nix { inherit lib; };
in
{
  den.aspects.umbriel = {
    nixos = { pkgs, ... }: {
      imports = [ inputs.nix-pkgs.nixosModules.umbriel ];
      programs.umbriel.enable = true;
      programs.umbriel.package = pkgs.umbriel;
      xdg.portal.config.umbriel = {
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

    homeManager =
      { config, host, ... }:
      let
        inherit (displayConfig host) outputs;
        colors = config.lib.stylix.colors.withHashtag;
        font = "${config.stylix.fonts.sansSerif.name} ${toString config.stylix.fonts.sizes.desktop}";
      in
      {
        programs.umbriel = {
          enable = true;
          settings = {
            general = {
              autostart = [ "noctalia" ];
              show_cheatsheet = false;
            };
            input = {
              keyboard.numlock_toggle = true;
              cursor = {
                theme = config.stylix.cursor.name;
                size = config.stylix.cursor.size;
              };
              touchpad = {
                tap = true;
                natural_scroll = true;
                disable_while_typing = true;
              };
            };
            layout = {
              mode = "scrolling";
              gap = 12;
              extent_presets = [
                0.33333
                0.5
                0.66667
              ];
              scrolling.default_extent_fraction = 0.5;
            };
            hot_corners.top_left.enabled = false;
            appearance = {
              border_width = 2;
              corner_radius = 12;
              title_bar = {
                mode = "off";
                inherit font;
              };
              tab_bar = { inherit font; };
              prefer_no_csd = true;
              blur.enabled = true;
              shadow = {
                enabled = true;
                softness = 30;
                offset_x = 0;
                offset_y = 5;
              };
            };
            # Keep the compositor palette in sync with the same Stylix theme as Luciole.
            colors = {
              background = colors.base00;
              text_primary = colors.base05;
              text_muted = colors.base04;
              accent_primary = colors.base0D;
              accent_secondary = colors.base0E;
              warning = colors.base0A;
              error = colors.base08;
              insert_hint = "${colors.base0D}80";
              backdrop = colors.base00;
              shadow = "${colors.base00}7F";
              border = {
                focused = colors.base0D;
                unfocused = colors.base03;
                outer = colors.base01;
              };
              overview = {
                background_tint = "${colors.base00}30";
                workspace_background = "${colors.base00}44";
                badge = colors.base0D;
              };
              tab_bar = {
                background = colors.base01;
                text = colors.base04;
                active = colors.base0D;
                active_text = colors.base00;
                active_unfocused = colors.base02;
                active_unfocused_text = colors.base05;
                urgent = colors.base08;
                urgent_text = colors.base00;
              };
              title_bar = {
                background = colors.base02;
                background_unfocused = colors.base01;
                text = colors.base05;
                text_unfocused = colors.base04;
                close = colors.base08;
                maximize = colors.base0D;
                minimize = colors.base0A;
                close_glyph = colors.base00;
                close_glyph_hover = colors.base00;
                maximize_glyph = colors.base00;
                maximize_glyph_hover = colors.base00;
                minimize_glyph = colors.base00;
                minimize_glyph_hover = colors.base00;
              };
            };
            # Rules are applied in order; later matches override earlier ones.
            window_rule = [
              {
                blur = true;
                opacity = 0.9;
              }
              {
                match.app_id = [
                  "^dev[.]noctalia[.]Noctalia[.]Settings$"
                  "^dev[.]noctalia[.]Noctalia$"
                  "^gnome-calculator$"
                  "^galculator$"
                  "^blueman-manager$"
                  "^org[.]gnome[.]Nautilus$"
                  "^xdg-desktop-portal$"
                ];
                default_floating = true;
              }
              {
                match.app_id = [
                  "^gnome-control-center$"
                  "^pavucontrol$"
                  "^nm-connection-editor$"
                ];
                default_floating = false;
                default_scrolling_extent = 0.5;
              }
              {
                match.app_id = [
                  "^vlc$"
                  "^org[.]videolan[.]VLC$"
                ];
                opacity = 1.0;
              }
              {
                match = {
                  app_id = "brave-browser$";
                  title = "[Pp][Ii][Cc][Tt][Uu][Rr][Ee].?[Ii][Nn].?[Pp][Ii][Cc][Tt][Uu][Rr][Ee]";
                };
                opacity = 1.0;
              }
            ];
            # Umbriel mirrors background surfaces into workspace previews natively.
            overview.workspace_wallpaper = true;
            # Use upstream's recommended Noctalia layer blur rules.
            layer_rule = [
              {
                match.namespace = "^noctalia-(bar-[^\"]+|notification|dock|panel|attached-panel|osd|desktop-widget-[^\"]*)$";
                blur = true;
                blur_ignore_alpha = 0.4;
                blur_popups = true;
              }
              {
                match.namespace = "^noctalia-(notification|dock|panel|attached-panel|osd)$";
                blur_optimized = false;
              }
            ];
            output = builtins.listToAttrs (
              map (o: {
                inherit (o) name;
                value = {
                  enabled = !o.off;
                  inherit (o) scale;
                }
                // lib.optionalAttrs (o.mode != null) {
                  inherit (o) mode;
                }
                // lib.optionalAttrs (o.position != null) {
                  position = [
                    o.position.x
                    o.position.y
                  ];
                };
              }) outputs
            );
            keybinds = {
              "Mod+Shift+Slash" = {
                action = "cheatsheet-open";
                repeat = false;
              };
              "Mod+T" = {
                action = "spawn ghostty";
                repeat = false;
              };
              "Mod+B" = {
                action = "spawn brave";
                repeat = false;
              };
              "Mod+E" = {
                action = "spawn luciole";
                repeat = false;
              };
              "Mod+S" = {
                action = "spawn gnome-text-editor";
                repeat = false;
              };
              "Mod+Space" = {
                action = "spawn noctalia msg panel-toggle launcher";
                repeat = false;
              };
              "Mod+Shift+Space" = {
                action = "spawn noctalia msg panel-toggle control-center";
                repeat = false;
              };
              "Mod+Ctrl+Space" = {
                action = "spawn noctalia msg panel-toggle session";
                repeat = false;
              };
              "Mod+Shift+Comma" = {
                action = "spawn noctalia msg settings-toggle";
                repeat = false;
              };
              "Super+Alt+L" = {
                action = "spawn noctalia msg session lock";
                repeat = false;
              };
              "XF86AudioRaiseVolume" = {
                action = "spawn noctalia msg volume-up";
                allow_when_locked = true;
              };
              "XF86AudioLowerVolume" = {
                action = "spawn noctalia msg volume-down";
                allow_when_locked = true;
              };
              "XF86AudioMute" = {
                action = "spawn noctalia msg volume-mute";
                allow_when_locked = true;
              };
              "XF86AudioMicMute" = {
                action = "spawn noctalia msg mic-mute";
                allow_when_locked = true;
              };
              "XF86MonBrightnessUp" = {
                action = "spawn noctalia msg brightness-up";
                allow_when_locked = true;
              };
              "XF86MonBrightnessDown" = {
                action = "spawn noctalia msg brightness-down";
                allow_when_locked = true;
              };
              "XF86AudioPlay" = {
                action = "spawn noctalia msg media toggle";
                allow_when_locked = true;
              };
              "XF86AudioPause" = {
                action = "spawn noctalia msg media toggle";
                allow_when_locked = true;
              };
              "XF86AudioStop" = {
                action = "spawn noctalia msg media stop";
                allow_when_locked = true;
              };
              "XF86AudioPrev" = {
                action = "spawn noctalia msg media previous";
                allow_when_locked = true;
              };
              "XF86AudioNext" = {
                action = "spawn noctalia msg media next";
                allow_when_locked = true;
              };
              "Mod+D" = {
                action = "overview-toggle";
                repeat = false;
              };
              "Mod+Tab" = {
                action = "overview-toggle";
                repeat = false;
              };
              "Mod+Q" = {
                action = "window-close";
                repeat = false;
              };
              "Mod+Left" = "window-focus-left";
              "Mod+Down" = "window-focus-down";
              "Mod+Up" = "window-focus-up";
              "Mod+Right" = "window-focus-right";
              "Mod+H" = "window-focus-left";
              "Mod+J" = "workspace-next";
              "Mod+K" = "workspace-previous";
              "Mod+L" = "window-focus-right";
              "Mod+U" = "window-focus-down";
              "Mod+I" = "window-focus-up";
              "Mod+Ctrl+Left" = "column-move-left";
              "Mod+Ctrl+Down" = "window-move-down";
              "Mod+Ctrl+Up" = "window-move-up";
              "Mod+Ctrl+Right" = "column-move-right";
              "Mod+Ctrl+H" = "column-move-left";
              "Mod+Ctrl+J" = "window-move-down";
              "Mod+Ctrl+K" = "window-move-up";
              "Mod+Ctrl+L" = "column-move-right";
              "Mod+Shift+Left" = "output-focus-left";
              "Mod+Shift+Ctrl+Left" = "column-move-to-output-left";
              "Mod+Shift+Down" = "output-focus-down";
              "Mod+Shift+Ctrl+Down" = "column-move-to-output-down";
              "Mod+Shift+Up" = "output-focus-up";
              "Mod+Shift+Ctrl+Up" = "column-move-to-output-up";
              "Mod+Shift+Right" = "output-focus-right";
              "Mod+Shift+Ctrl+Right" = "column-move-to-output-right";
              "Mod+Page_Down" = "workspace-next";
              "Mod+Ctrl+Page_Down" = "column-move-to-workspace-next";
              "Mod+WheelDown" = {
                action = "workspace-next";
                cooldown_ms = 150;
              };
              "Mod+Ctrl+WheelDown" = {
                action = "column-move-to-workspace-next";
                cooldown_ms = 150;
              };
              "Mod+Page_Up" = "workspace-previous";
              "Mod+Ctrl+Page_Up" = "column-move-to-workspace-previous";
              "Mod+WheelUp" = {
                action = "workspace-previous";
                cooldown_ms = 150;
              };
              "Mod+Ctrl+WheelUp" = {
                action = "column-move-to-workspace-previous";
                cooldown_ms = 150;
              };
              "Mod+1" = "workspace-switch --index 1";
              "Mod+Ctrl+1" = "column-move-to-workspace --index 1";
              "Mod+2" = "workspace-switch --index 2";
              "Mod+Ctrl+2" = "column-move-to-workspace --index 2";
              "Mod+3" = "workspace-switch --index 3";
              "Mod+Ctrl+3" = "column-move-to-workspace --index 3";
              "Mod+4" = "workspace-switch --index 4";
              "Mod+Ctrl+4" = "column-move-to-workspace --index 4";
              "Mod+5" = "workspace-switch --index 5";
              "Mod+Ctrl+5" = "column-move-to-workspace --index 5";
              "Mod+6" = "workspace-switch --index 6";
              "Mod+Ctrl+6" = "column-move-to-workspace --index 6";
              "Mod+7" = "workspace-switch --index 7";
              "Mod+Ctrl+7" = "column-move-to-workspace --index 7";
              "Mod+8" = "workspace-switch --index 8";
              "Mod+Ctrl+8" = "column-move-to-workspace --index 8";
              "Mod+9" = "workspace-switch --index 9";
              "Mod+Ctrl+9" = "column-move-to-workspace --index 9";
              "Mod+BracketLeft" = "window-consume-or-expel-left";
              "Mod+BracketRight" = "window-consume-or-expel-right";
              # Closest available actions: Umbriel has no unconditional expel action.
              "Mod+Comma" = "window-consume-from-right";
              "Mod+Period" = "window-consume-or-expel-right";
              "Mod+R" = "window-cycle-primary-extent";
              "Mod+Shift+R" = "window-cycle-primary-extent-back";
              "Mod+F" = "window-toggle-maximize";
              "Mod+Shift+F" = "window-toggle-fullscreen";
              "Mod+M" = "window-toggle-maximize-to-edges";
              "Mod+C" = "column-center";
              # Umbriel can center the focused column, not all visible columns.
              "Mod+Ctrl+C" = "column-center";
              "Mod+Minus" = "window-modify-primary-extent -0.1";
              "Mod+Equal" = "window-modify-primary-extent +0.1";
              "Mod+Shift+Minus" = "window-modify-secondary-extent -0.1";
              "Mod+Shift+Equal" = "window-modify-secondary-extent +0.1";
              "Mod+V" = "window-toggle-floating";
              "Mod+Shift+V" = "window-focus-switch-floating";
              "Mod+W" = "column-toggle-tabbed";
              "Print" = {
                action = "spawn noctalia msg screenshot-region";
                repeat = false;
              };
              "Ctrl+Print" = {
                action = "spawn noctalia msg screenshot-fullscreen";
                repeat = false;
              };
              "Alt+Print" = {
                action = "spawn noctalia msg screenshot-window";
                repeat = false;
              };
              "Mod+Escape" = {
                action = "shortcuts-inhibit-toggle";
                allow_when_inhibited = true;
                repeat = false;
              };
              "Mod+Shift+E" = {
                action = "session-quit";
                repeat = false;
              };
              "Ctrl+Alt+Delete" = {
                action = "session-quit";
                repeat = false;
              };
              "Mod+Shift+P" = {
                action = "dpms-off";
                repeat = false;
              };
            };
          };
        };
      };
  };
}
