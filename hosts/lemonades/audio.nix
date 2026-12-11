{ lib, pkgs, ... }:
let
  ucm = pkgs.symlinkJoin {
    name = "lemonades-ucm";
    paths = [ pkgs.alsa-ucm-conf ];
    postBuild = ''
      cd "$out/share/alsa/ucm2"
      install -Dm644 ${./ucm/SM8250-OnePlus-9R.conf} Qualcomm/sm8250/SM8250-OnePlus-9R.conf
      install -Dm644 ${./ucm/OnePlus9R-HiFi.conf} Qualcomm/sm8250/OnePlus9R-HiFi.conf
      mkdir -p conf.d/sm8250
      ln -sfn ../../Qualcomm/sm8250/SM8250-OnePlus-9R.conf conf.d/sm8250/SM8250-OnePlus-9R.conf
    '';
  };
  ucmPath = "${ucm}/share/alsa/ucm2";
in
{
  services.pipewire.alsa.support32Bit = lib.mkForce false;

  environment.sessionVariables.ALSA_CONFIG_UCM2 = ucmPath;
  systemd.user.services.wireplumber.environment.ALSA_CONFIG_UCM2 = ucmPath;
  services.pipewire.wireplumber.extraConfig."51-lemonades-audio" = {
    # Keep the saved per-device volume when a Bluetooth transport reconnects.
    "monitor.bluez.properties"."bluez5.enable-hw-volume" = false;

    "monitor.alsa.rules" = [
      {
        matches = [ { "node.name" = "~alsa_output.platform-sound.*"; } ];
        actions.update-props = {
          "audio.format" = "S16LE";
          "audio.rate" = 48000;
          "audio.allowed-rates" = [ 48000 ];
          "api.alsa.period-size" = 1024;
          "api.alsa.period-num" = 4;
          "api.alsa.headroom" = 1024;
          "api.alsa.disable-mmap" = true;
        };
      }
    ];
  };
}
