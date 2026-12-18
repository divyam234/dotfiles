_: {
  den.hosts.aarch64-linux.lemonades = {
    postgres.primaryHost = "netcup";
    postgres.proxyHost = "lemonades";
    stash.cacheDir = "/mnt/drive/stash";

    # Niri uses the external MST monitors for the docked desktop.
    outputs = [
      {
        name = "DSI-1";
        off = true;
        scale = 2.0;
      }
      {
        name = "DP-2";
        mode = "1920x1080@74.973";
        scale = 1.25;
        position = {
          x = 0;
          y = 0;
        };
      }
      {
        name = "DP-3";
        mode = "1920x1080@74.973";
        scale = 1.25;
        position = {
          x = 1536;
          y = 0;
        };
      }
    ];
    greeter = {
      session = "niri";
      output.scale = null;
      output.refreshRate = "DSI-1:60; DP-2:74.973; DP-3:74.973";
    };
    users.bhunter = { };
  };
}
