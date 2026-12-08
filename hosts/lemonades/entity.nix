_: {
  den.hosts.aarch64-linux.lemonades = {
    # Let both compositors discover the phone panel and external displays.
    outputs = [ ];
    greeter = {
      session = "phosh";
      output.scale = 2.0;
    };
    users.bhunter = { };
  };
}
