{
  # Buffyboard draws directly to fbdev; it must not compete with Wayland.
  systemd.services.buffyboard.enable = false;
}
