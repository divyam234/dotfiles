{ den, ... }:
{
  den.aspects.modern-unix = {
    homeManager =
      { pkgs, lib, ... }:
      {
        home.packages = with pkgs; [
          chafa
          choose
          delta
          duf
          dust
          dysk
          eza
          fd
          ffmpeg-full
          file
          gdb
          glow
          gomi
          grex
          gdu
          gum
          hexyl
          hyperfine
          imagemagick
          jnv
          jqp
          jq
          lm_sensors
          moreutils
          ncdu
          nh
          nix-output-monitor
          nvd
          ouch
          pciutils
          procs
          ripgrep
          sd
          systemctl-tui
          tailspin
          tealdeer
          tokei
          tree
          unzip
          usbutils
          xxd
          yq-go
          zoxide
          zstd
        ];

        programs = {
          bat.enable = true;

          btop = {
            enable = true;
            settings.shown_gpus = "";
          };

          broot.enable = true;

          yazi = {
            enable = true;
            shellWrapperName = "yy";
          };
        };
      };
  };
}
