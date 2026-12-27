{ den, ... }:
{
  den.aspects.sublime = {
    homeManager =
      {
        config,
        pkgs,
        ...
      }:
      let
        sublimeTextMimeTypes = [
          "text/plain"
          "application/x-zerosize"
        ];
      in
      {
        home.packages = [ pkgs.sublime ];

        xdg.mimeApps = {
          enable = true;
          defaultApplications = builtins.listToAttrs (
            map (mime: {
              name = mime;
              value = [ "sublime_text.desktop" ];
            }) sublimeTextMimeTypes
          );
        };

        stylix.targets.sublime-text.enable = true;

        xdg.configFile = {
          "sublime-text/Packages/User/Preferences.sublime-settings".text = builtins.toJSON {
            theme = "Stylix.sublime-theme";
            color_scheme = "Packages/User/Stylix.sublime-color-scheme";

            font_face = config.stylix.fonts.monospace.name;
            font_size = config.stylix.fonts.sizes.applications;

            line_padding_top = 2;
            line_padding_bottom = 2;

            animation_enabled = false;
            caret_style = "smooth";

            highlight_line = true;
            highlight_gutter = true;
            highlight_modified_tabs = true;

            draw_minimap_border = true;
            always_show_minimap_viewport = true;
            overlay_scroll_bars = "enabled";

            # Tinted collapses the tab close button when this is false.
            show_tab_close_buttons = true;

            indent_guide_options = [
              "draw_normal"
              "draw_active"
            ];

            translate_tabs_to_spaces = true;
            trim_trailing_white_space_on_save = true;
            update_check = false;
          };
        };
      };
  };
}
