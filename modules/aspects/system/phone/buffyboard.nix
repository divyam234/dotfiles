{
  den,
  ...
}:
{
  den.aspects.phone-console.nixos =
    { pkgs, ... }:
    let
      buffyboard = pkgs.callPackage ../../../../packages/buffyboard { };
    in
    {
      # Buffyboard writes to the framebuffer and injects keys through uinput.
      # uinput, evdev and the touchscreen driver are built into the kernels.

      # Match the legible console font used on these panels.
      console.font = "ter-128n";
      console.packages = [ pkgs.terminus_font ];

      environment.systemPackages = [ buffyboard ];

      systemd.services.buffyboard = {
        description = "Touchscreen keyboard (Buffyboard)";
        wantedBy = [ "multi-user.target" ];
        after = [
          "systemd-udev-trigger.service"
          "systemd-vconsole-setup.service"
        ];
        serviceConfig = {
          ExecStart = "${buffyboard}/bin/buffyboard";
          Restart = "always";
          RestartSec = "2s";
        };
      };

      # Do not autologin as root or bypass the existing NixOS login policy.
      # This unit runs on the real root filesystem, not the early initrd.
    };
}
