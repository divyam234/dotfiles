_: {
  den.aspects.agy = {
    homeManager =
      { pkgs, ... }:
      {
        home.packages = [ pkgs.antigravity-cli ];

        # Match the native unit so `agy remote-control status` can find it.
        systemd.user.services.antigravity-cli-daemon = {
          Unit = {
            Description = "Antigravity remote control";
            After = [ "network.target" ];
            StartLimitIntervalSec = 0;
          };
          Install.WantedBy = [ "default.target" ];
          Service = {
            Type = "simple";
            ExecStart = "${pkgs.antigravity-cli}/bin/agy remote-control serve";
            Restart = "on-failure";
            RestartSec = "10s";
            RestartPreventExitStatus = 3;
            TimeoutStopSec = "30s";
          };
        };
      };
  };
}
