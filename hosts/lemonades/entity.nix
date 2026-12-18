_: {
  den.hosts.aarch64-linux.lemonades = {
    postgres.primaryHost = "netcup";
    postgres.proxyHost = "lemonades";
    stash.cacheDir = "/mnt/drive/stash";

    # Niri uses the external monitors for the docked desktop.
    # Match MST monitors by EDID description so left/right order stays fixed
    # even if DP-2/DP-3 enumerate in a different order across reboots or ports.
    outputs = [
      {
        name = "DSI-1";
        off = true;
        scale = 2.0;
      }
      {
        name = "DP-1";
        mode = "1920x1080@74.973";
        scale = 1.25;
      }
      {
        name = "Lenovo Group Limited L22e-40 UMW1DC64";
        mode = "1920x1080@74.973";
        scale = 1.25;
        position = {
          x = 0;
          y = 0;
        };
      }
      {
        name = "LG Electronics LG FULL HD 104NTGY0L167";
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
      output.refreshRate = "DSI-1:60; DP-1:74.973; DP-2:74.973; DP-3:74.973";
    };
    users.bhunter = { };
  };
}
