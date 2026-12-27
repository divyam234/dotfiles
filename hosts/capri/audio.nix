{
  services.pipewire = {
    socketActivation = false;
    wireplumber.extraConfig."10-headless-bluetooth" = {
      "wireplumber.profiles".main."monitor.bluez.seat-monitoring" = "disabled";
    };
  };

  systemd.user.services = {
    wireplumber.wantedBy = [ "default.target" ];
    pipewire-pulse.wantedBy = [ "default.target" ];
  };
}
