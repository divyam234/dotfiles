{ pkgs, ... }:
let
  ucm = pkgs.runCommand "lemonades-ucm" { } ''
    mkdir -p "$out/share/alsa"
    cp -r ${pkgs.alsa-ucm-conf}/share/alsa/ucm2 "$out/share/alsa/"
    chmod -R u+w "$out/share/alsa/ucm2"
    cd "$out/share/alsa/ucm2"
    mkdir -p Qualcomm/sm8250 conf.d/sm8250
    cat > Qualcomm/sm8250/SM8250-OnePlus-9R.conf <<'EOF'
    Syntax 3
    SectionUseCase."HiFi" {
      File "/Qualcomm/sm8250/OnePlus9R-HiFi.conf"
      Comment "Stereo Speakers"
    }
    SectionUseCase."HDMI" {
      File "/Qualcomm/sm8250/OnePlus9R-HDMI.conf"
      Comment "DisplayPort / HDMI"
    }
    EOF
    cat > Qualcomm/sm8250/OnePlus9R-HiFi.conf <<'EOF'
    SectionVerb {
      EnableSequence [ cset "name='TERT_MI2S_RX Audio Mixer MultiMedia1' 1" ]
      DisableSequence [ cset "name='TERT_MI2S_RX Audio Mixer MultiMedia1' 0" ]
      Value { TQ "HiFi" }
    }
    SectionDevice."Speaker" {
      Comment "Stereo Speakers"
      Value {
        PlaybackPriority 200
        PlaybackPCM "hw:''${CardId},0"
        PlaybackRate 48000
        PlaybackChannels 2
      }
    }
    EOF
    cat > Qualcomm/sm8250/OnePlus9R-HDMI.conf <<'EOF'
    SectionVerb {
      EnableSequence [ cset "name='DISPLAY_PORT_RX Audio Mixer MultiMedia2' 1" ]
      DisableSequence [ cset "name='DISPLAY_PORT_RX Audio Mixer MultiMedia2' 0" ]
      Value { TQ "HiFi" }
    }
    SectionDevice."HDMI" {
      Comment "DisplayPort / HDMI Output"
      Value {
        PlaybackPriority 100
        PlaybackPCM "hw:''${CardId},1"
        PlaybackRate 48000
        PlaybackChannels 2
        JackControl "DP0 Jack"
      }
    }
    EOF
    ln -sfn ../../Qualcomm/sm8250/SM8250-OnePlus-9R.conf conf.d/sm8250/SM8250-OnePlus-9R.conf
  '';
in
{
  environment.sessionVariables.ALSA_CONFIG_UCM2 = "${ucm}/share/alsa/ucm2";
  systemd.user.services.wireplumber.environment.ALSA_CONFIG_UCM2 = "${ucm}/share/alsa/ucm2";
  services.pipewire.wireplumber.extraConfig."51-lemonades-audio" = {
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
