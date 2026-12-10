{ den, lib, ... }:
let
  displayConfig = import ../../../lib/display-layout.nix { inherit lib; };
in
{
  den.schema.host = {
    options.greeter = lib.mkOption {
      type = lib.types.submodule {
        options = {
          session = lib.mkOption {
            type = lib.types.str;
            default = "niri";
            description = "Default session in the greeter's session picker.";
          };
          output = {
            scale = lib.mkOption {
              type = lib.types.nullOr (lib.types.addCheck lib.types.float (value: value > 0.0));
              default = 1.25;
              description = "Global greeter scale; null uses desktop output scales with automatic scaling for unlisted outputs.";
            };
            refreshRate = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "Per-output refresh rates in Hz, e.g. DSI-1:60; DP-1:74.973.";
            };
          };
        };
      };
      default = { };
      description = "Host-specific greeter settings.";
    };
  };

  den.aspects.noctalia-greeter = { user, ... }: {
    nixos =
      {
        config,
        host,
        pkgs,
        ...
      }:
      let
        inherit (displayConfig host) greeterLayout greeterScale greeterScales;
        colors = config.lib.stylix.colors.withHashtag;
      in
      {
        services.displayManager.noctalia-greeter = {
          enable = true;
          package = pkgs.noctalia-greeter;

          extraArgs = [
            "--session"
            host.greeter.session
            "--user"
            user.userName
          ];

          cursorTheme = {
            package = pkgs.bibata-cursors;
            name = "Bibata-Modern-Classic";
          };

          settings = {
            appearance = {
              scheme = "Synced";
              password_style = "random";
              hide_logo = true;
              scheme_selector_position = "hidden";
              font_family = config.stylix.fonts.sansSerif.name;
              theme_mode = if config.stylix.polarity == "light" then "light" else "dark";
              corner_radius_scale = 1.0;
              palette = {
                primary = colors.base0D;
                on_primary = colors.base00;
                secondary = colors.base0E;
                on_secondary = colors.base00;
                tertiary = colors.base0C;
                on_tertiary = colors.base00;
                error = colors.base08;
                on_error = colors.base00;
                surface = colors.base00;
                on_surface = colors.base05;
                surface_variant = colors.base01;
                on_surface_variant = colors.base04;
                outline = colors.base03;
                shadow = colors.base00;
                hover = colors.base0C;
                on_hover = colors.base00;
              };
              wallpaper = {
                path = toString config.stylix.image;
                fill_mode = "crop";
                blur = 0.3;
                tint = 0.2;
              };
            };
            clock.position = "top-center";
            cursor.size = 24;
            output = {
              layout = greeterLayout;
            }
            // (if greeterScale != null then { scale = greeterScale; } else { scales = greeterScales; })
            // lib.optionalAttrs (host.greeter.output.refreshRate != null) {
              refresh_rate = host.greeter.output.refreshRate;
            };
            session.default = host.greeter.session;
            user.default = user.userName;
          };
        };
      };
  };
}
