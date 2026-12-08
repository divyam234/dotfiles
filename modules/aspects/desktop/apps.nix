{ den, ... }:
{
  den.aspects.desktop-apps = {
    homeManager =
      { lib, pkgs, ... }:
      {
        home.packages =
          with pkgs;
          [
            baobab
            gnome-disk-utility
            gparted
            localsend
            mission-center
            pavucontrol
            pdfcraft
            wl-clipboard
            brightnessctl
            playerctl
            telegram-desktop
            hakone
            obs-studio
            ddcutil
            upower
          ]
          ++ lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [
            sonora
            probe
          ];

        xdg.mimeApps = {
          enable = true;
          defaultApplications =
            lib.genAttrs [
              "video/mp4"
              "video/mpeg"
              "video/ogg"
              "video/quicktime"
              "video/webm"
              "video/x-matroska"
              "video/x-msvideo"
              "video/x-ms-wmv"
              "audio/aac"
              "audio/flac"
              "audio/mp4"
              "audio/mpeg"
              "audio/ogg"
              "audio/x-wav"
              "application/ogg"
              "application/x-matroska"
            ] (_: [ "hakone.desktop" ])
            // {
              "application/pdf" = [ "ai.storyteller.pdfcraft.desktop" ];
            };
        };
      };
  };
}
