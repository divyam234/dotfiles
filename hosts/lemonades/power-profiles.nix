{ lib, pkgs, ... }:
let
  tunedNoGui = pkgs.runCommand "tuned-no-gui-${pkgs.tuned.version}" { } ''
    mkdir -p "$out"
    ${pkgs.lndir}/bin/lndir -silent "${pkgs.tuned}" "$out"
    rm -f "$out/bin/tuned-gui" "$out/bin/.tuned-gui-wrapped" \
      "$out/share/applications/tuned-gui.desktop"
  '';
in
{
  # The stock PPD has no CPU backend for qcom-cpufreq-hw. Use TuneD's
  # compatible D-Bus API so Noctalia can expose all three profiles.
  services.power-profiles-daemon.enable = lib.mkForce false;
  services.tuned = {
    enable = true;
    package = tunedNoGui;
    ppdSupport = true;
    ppdSettings = {
      main = {
        default = "performance";
        battery_detection = false;
      };
      profiles = {
        power-saver = "lemonades-powersave";
        balanced = "lemonades-balanced";
        performance = "lemonades-performance";
      };
      battery = lib.mkForce { };
    };

    # CPU-only profiles: leave GPU, idle states, thermal protection,
    # USB/PCIe power management, storage and network settings alone.
    profiles = {
      lemonades-balanced.cpu.governor = "schedutil";
      lemonades-performance.cpu.governor = "performance";
      lemonades-powersave = {
        cpu.governor = "schedutil";
        # Approximately 70% of the current SM8250 cluster maxima,
        # rounded down to available OPPs. TuneD restores the original
        # limits when leaving this profile.
        sysfs = {
          "/sys/devices/system/cpu/cpufreq/policy0/scaling_max_freq" = 1248000;
          "/sys/devices/system/cpu/cpufreq/policy4/scaling_max_freq" = 1670400;
          "/sys/devices/system/cpu/cpufreq/policy7/scaling_max_freq" = 1977600;
        };
      };
    };
  };

  # Install only the existing CLI, not PPD's competing D-Bus service.
  environment.systemPackages = [
    (pkgs.runCommand "lemonades-powerprofilesctl" { } ''
      mkdir -p "$out/bin"
      ln -s ${pkgs.power-profiles-daemon}/bin/powerprofilesctl "$out/bin/powerprofilesctl"
    '')
  ];
}
