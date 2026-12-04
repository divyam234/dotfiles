{ den, ... }:
{
  den.aspects.gnome-apps = {
    homeManager =
      { pkgs, ... }:
      {
        home.packages = with pkgs; [
          adw-gtk3
          pix
          file-roller
          nwg-look
        ];

        dconf.settings = {
          "org/gnome/desktop/interface" = {
            color-scheme = "prefer-dark";
            gtk-theme = "adw-gtk3";
          };

          "org/gtk/settings/file-chooser" = {
            sort-directories-first = true;
          };

        };

        xdg.mimeApps = {
          enable = true;
          defaultApplications = {
            "inode/directory" = [ "dev.noctalia.luciole.desktop" ];
            "image/jpeg" = [ "pix.desktop" ];
            "image/png" = [ "pix.desktop" ];
            "image/webp" = [ "pix.desktop" ];
            "image/gif" = [ "pix.desktop" ];
          };
        };
      };
  };
}
