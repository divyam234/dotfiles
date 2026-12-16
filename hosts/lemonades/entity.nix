_: {
  den.hosts.aarch64-linux.lemonades = {
    postgres.primaryHost = "netcup";
    postgres.proxyHost = "lemonades";
    stash.cacheDir = "/mnt/drive/stash";

    # Niri uses the external monitor for the docked desktop.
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
    ];
    greeter = {
      session = "niri";
      output.scale = null;
      output.refreshRate = "DSI-1:60; DP-1:74.973";
    };
    users.bhunter = { };
  };
}
