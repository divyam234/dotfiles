{
  den,
  lib,
  ...
}:
let
  displayConfig = import ../../../lib/display-layout.nix { inherit lib; };
in
{
  den.schema.host =
    { config, lib, ... }:
    let
      positiveFloat = lib.types.addCheck lib.types.float (value: value > 0.0);
    in
    {
      options = {
        outputs = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                name = lib.mkOption {
                  type = lib.types.str;
                  description = "Output connector name (e.g. eDP-1, HDMI-A-1).";
                };
                mode = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  example = "1920x1080@74.973";
                  description = "Display mode string.";
                };
                scale = lib.mkOption {
                  type = positiveFloat;
                  default = 1.0;
                  description = "Output scale factor.";
                };
                position = lib.mkOption {
                  type = lib.types.nullOr (
                    lib.types.submodule {
                      options = {
                        x = lib.mkOption {
                          type = lib.types.int;
                          default = 0;
                        };
                        y = lib.mkOption {
                          type = lib.types.int;
                          default = 0;
                        };
                      };
                    }
                  );
                  default = null;
                  description = "Output position.";
                };
                off = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = "Whether this output is disabled.";
                };
              };
            }
          );
          default = [ { name = "eDP-1"; } ];
          description = "Monitor output configuration for niri.";
        };
      };

      config.assertions = [
        {
          assertion = lib.all (output: !(output.off && output.mode != null)) config.outputs;
          message = "Disabled outputs must not declare a display mode.";
        }
      ];
    };

  den.aspects.niri = {
    nixos =
      {
        pkgs,
        ...
      }:
      {
        programs.niri = {
          enable = true;
          package = pkgs.niri;
          useNautilus = false;
        };

        environment.systemPackages = [ pkgs.xwayland-satellite ];
      };

    homeManager =
      {
        config,
        host,
        lib,
        ...
      }:
      let
        inherit (displayConfig host) outputs;
        colors = config.lib.stylix.colors;
        renderOutput =
          o:
          let
            mode = o.mode or null;
            scale = o.scale or 1.0;
            position = o.position or null;
          in
          ''
            output "${o.name}" {
                ${if o.off or false then "off" else ""}
                ${if mode != null then "mode \"${mode}\"" else ""}
                scale ${toString scale}
                ${if position != null then "position x=${toString position.x} y=${toString position.y}" else ""}
            }
          '';
        outputConfig = lib.concatStringsSep "\n" (map renderOutput outputs);
      in
      {
        xdg.configFile."niri/config.kdl".text = ''
          config-notification {
              disable-failed
          }

          gestures {
              hot-corners {
                  off
              }
          }

          input {
              keyboard {
                  xkb {}
                  numlock
              }

              touchpad {
                  tap
                  dwt
                  natural-scroll
              }
          }

          layout {
              background-color "transparent"
              gaps 12
              center-focused-column "never"

              preset-column-widths {
                  proportion 0.33333
                  proportion 0.5
                  proportion 0.66667
              }

              default-column-width { proportion 0.5; }

              focus-ring {
                  width 2
                  active-color "#${colors.base0D}"
                  inactive-color "#${colors.base03}"
              }

              border { off; }

              shadow {
                  on
                  softness 30
                  spread 5
                  offset x=0 y=5
                  color "#0007"
              }
              struts {
              }
          }

          spawn-at-startup "noctalia"

          environment {
            XDG_CURRENT_DESKTOP "niri"
          }

          hotkey-overlay {
              skip-at-startup
          }

          prefer-no-csd
          screenshot-path "~/Pictures/Screenshot from %Y-%m-%d %H-%M-%S.png"

          animations {
              workspace-switch {
                  spring damping-ratio=0.80 stiffness=523 epsilon=0.0001
              }
              window-open {
                  duration-ms 150
                  curve "ease-out-expo"
              }
              window-close {
                  duration-ms 150
                  curve "ease-out-quad"
              }
              horizontal-view-movement {
                  spring damping-ratio=0.85 stiffness=423 epsilon=0.0001
              }
              window-movement {
                  spring damping-ratio=0.75 stiffness=323 epsilon=0.0001
              }
              window-resize {
                  spring damping-ratio=0.85 stiffness=423 epsilon=0.0001
              }
              config-notification-open-close {
                  spring damping-ratio=0.65 stiffness=923 epsilon=0.001
              }
              screenshot-ui-open {
                  duration-ms 200
                  curve "ease-out-quad"
              }
              overview-open-close {
                  spring damping-ratio=0.85 stiffness=800 epsilon=0.0001
              }
          }

          window-rule {
              geometry-corner-radius 10
              clip-to-geometry true
              background-effect {
                  blur true
              }
          }

          window-rule {
              match app-id="dev.noctalia.Noctalia.Settings"
              open-floating true
          }

          window-rule {
              match app-id=r#"^org\.gnome\."#
              draw-border-with-background false
              geometry-corner-radius 12
              clip-to-geometry true
          }

          window-rule {
              match app-id=r#"^org\.wezfurlong\.wezterm$"#
              match app-id="Alacritty"
              match app-id="zen"
              match app-id="com.mitchellh.ghostty"
              match app-id="kitty"
              draw-border-with-background false
          }

          window-rule {
              match app-id=r#"^gnome-calculator$"#
              match app-id=r#"^galculator$"#
              match app-id=r#"^blueman-manager$"#
              match app-id=r#"^org\.gnome\.Nautilus$"#
              match app-id=r#"^xdg-desktop-portal$"#
              open-floating true
          }

          window-rule {
              match app-id=r#"^gnome-control-center$"#
              match app-id=r#"^pavucontrol$"#
              match app-id=r#"^nm-connection-editor$"#
              default-column-width { proportion 0.5; }
              open-floating false
          }

          window-rule {
              opacity 0.9
              exclude app-id=r#"^(vlc|org\.videolan\.VLC)$"#
          }

          window-rule {
              match app-id=r#"brave-browser$"# title=r#"(?i)picture.?in.?picture"#
              opacity 1.0
          }
          window-rule {
              geometry-corner-radius 12
              clip-to-geometry true
              tiled-state true
              draw-border-with-background false
          }

          // Keep Noctalia's stationary wallpaper visible behind every workspace and in
          // the overview without installing a separate wallpaper daemon.
          layer-rule {
              match namespace="^noctalia-wallpaper"
              place-within-backdrop true
          }

          overview {
              workspace-shadow { off; }
          }

          debug {
              honor-xdg-activation-with-invalid-serial
          }

          binds {
              Mod+Shift+Slash { show-hotkey-overlay; }

              Mod+T hotkey-overlay-title="Open Ghostty" { spawn "ghostty"; }
              Mod+B hotkey-overlay-title="Open Brave" { spawn "brave"; }
              Mod+E hotkey-overlay-title="Open Files" { spawn "luciole"; }
              Mod+S hotkey-overlay-title="Open Text Editor" { spawn "gnome-text-editor"; }
              Mod+Space hotkey-overlay-title="Open Noctalia launcher" { spawn "noctalia" "msg" "panel-toggle" "launcher"; }
              Mod+Shift+Space hotkey-overlay-title="Open Noctalia control center" { spawn "noctalia" "msg" "panel-toggle" "control-center"; }
              Mod+Ctrl+Space hotkey-overlay-title="Open Noctalia session menu" { spawn "noctalia" "msg" "panel-toggle" "session"; }
              Mod+Shift+Comma hotkey-overlay-title="Open Noctalia settings" { spawn "noctalia" "msg" "settings-toggle"; }
              Super+Alt+L hotkey-overlay-title="Lock with Noctalia" { spawn "noctalia" "msg" "session" "lock"; }

              XF86AudioRaiseVolume allow-when-locked=true { spawn "noctalia" "msg" "volume-up"; }
              XF86AudioLowerVolume allow-when-locked=true { spawn "noctalia" "msg" "volume-down"; }
              XF86AudioMute allow-when-locked=true { spawn "noctalia" "msg" "volume-mute"; }
              XF86AudioMicMute allow-when-locked=true { spawn "noctalia" "msg" "mic-mute"; }
              XF86MonBrightnessUp allow-when-locked=true { spawn "noctalia" "msg" "brightness-up"; }
              XF86MonBrightnessDown allow-when-locked=true { spawn "noctalia" "msg" "brightness-down"; }

              XF86AudioPlay allow-when-locked=true { spawn "noctalia" "msg" "media" "toggle"; }
              XF86AudioPause allow-when-locked=true { spawn "noctalia" "msg" "media" "toggle"; }
              XF86AudioStop allow-when-locked=true { spawn "noctalia" "msg" "media" "stop"; }
              XF86AudioPrev allow-when-locked=true { spawn "noctalia" "msg" "media" "previous"; }
              XF86AudioNext allow-when-locked=true { spawn "noctalia" "msg" "media" "next"; }

              Mod+D repeat=false { toggle-overview; }
              Mod+Tab repeat=false { toggle-overview; }
              Mod+Q repeat=false { close-window; }

              Mod+Left { focus-column-left; }
              Mod+Down { focus-window-down; }
              Mod+Up { focus-window-up; }
              Mod+Right { focus-column-right; }
              Mod+H { focus-column-left; }
              Mod+J { focus-workspace-down; }
              Mod+K { focus-workspace-up; }
              Mod+L { focus-column-right; }
              Mod+U { focus-window-down; }
              Mod+I { focus-window-up; }

              Mod+Ctrl+Left { move-column-left; }
              Mod+Ctrl+Down { move-window-down; }
              Mod+Ctrl+Up { move-window-up; }
              Mod+Ctrl+Right { move-column-right; }
              Mod+Ctrl+H { move-column-left; }
              Mod+Ctrl+J { move-window-down; }
              Mod+Ctrl+K { move-window-up; }
              Mod+Ctrl+L { move-column-right; }

              Mod+Shift+Left { focus-monitor-left; }
              Mod+Shift+Down { focus-monitor-down; }
              Mod+Shift+Up { focus-monitor-up; }
              Mod+Shift+Right { focus-monitor-right; }

              Mod+Shift+Ctrl+Left { move-column-to-monitor-left; }
              Mod+Shift+Ctrl+Down { move-column-to-monitor-down; }
              Mod+Shift+Ctrl+Up { move-column-to-monitor-up; }
              Mod+Shift+Ctrl+Right { move-column-to-monitor-right; }

              Mod+Page_Down { focus-workspace-down; }
              Mod+Page_Up { focus-workspace-up; }
              Mod+Ctrl+Page_Down { move-column-to-workspace-down; }
              Mod+Ctrl+Page_Up { move-column-to-workspace-up; }

              Mod+WheelScrollDown cooldown-ms=150 { focus-workspace-down; }
              Mod+WheelScrollUp cooldown-ms=150 { focus-workspace-up; }
              Mod+Ctrl+WheelScrollDown cooldown-ms=150 { move-column-to-workspace-down; }
              Mod+Ctrl+WheelScrollUp cooldown-ms=150 { move-column-to-workspace-up; }

              Mod+1 { focus-workspace 1; }
              Mod+2 { focus-workspace 2; }
              Mod+3 { focus-workspace 3; }
              Mod+4 { focus-workspace 4; }
              Mod+5 { focus-workspace 5; }
              Mod+6 { focus-workspace 6; }
              Mod+7 { focus-workspace 7; }
              Mod+8 { focus-workspace 8; }
              Mod+9 { focus-workspace 9; }

              Mod+Ctrl+1 { move-column-to-workspace 1; }
              Mod+Ctrl+2 { move-column-to-workspace 2; }
              Mod+Ctrl+3 { move-column-to-workspace 3; }
              Mod+Ctrl+4 { move-column-to-workspace 4; }
              Mod+Ctrl+5 { move-column-to-workspace 5; }
              Mod+Ctrl+6 { move-column-to-workspace 6; }
              Mod+Ctrl+7 { move-column-to-workspace 7; }
              Mod+Ctrl+8 { move-column-to-workspace 8; }
              Mod+Ctrl+9 { move-column-to-workspace 9; }

              Mod+BracketLeft { consume-or-expel-window-left; }
              Mod+BracketRight { consume-or-expel-window-right; }
              Mod+Comma { consume-window-into-column; }
              Mod+Period { expel-window-from-column; }

              Mod+R { switch-preset-column-width; }
              Mod+Shift+R { switch-preset-column-width-back; }
              Mod+F { maximize-column; }
              Mod+Shift+F { fullscreen-window; }
              Mod+M { maximize-window-to-edges; }
              Mod+C { center-column; }
              Mod+Ctrl+C { center-visible-columns; }
              Mod+Minus { set-column-width "-10%"; }
              Mod+Equal { set-column-width "+10%"; }
              Mod+Shift+Minus { set-window-height "-10%"; }
              Mod+Shift+Equal { set-window-height "+10%"; }
              Mod+V { toggle-window-floating; }
              Mod+Shift+V { switch-focus-between-floating-and-tiling; }
              Mod+W { toggle-column-tabbed-display; }

              Print { screenshot; }
              Ctrl+Print { screenshot-screen; }
              Alt+Print { screenshot-window; }

              Mod+Escape allow-inhibiting=false { toggle-keyboard-shortcuts-inhibit; }
              Mod+Shift+E { quit; }
              Ctrl+Alt+Delete { quit; }
              Mod+Shift+P { power-off-monitors; }
          }
        ''
        + lib.optionalString (outputs != [ ]) ("\n" + outputConfig);
      };
  };
}
