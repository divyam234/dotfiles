{
  lib,
  pkgs,
  ...
}:
let
  # SM8250 handset kernel: core boot/storage drivers are built in, while
  # display/DP/Type-C/Iris/power drivers are loadable modules for faster testing.
  kernel = pkgs.callPackage ./kernel/build.nix { };
in
{
  boot = {
    kernelPackages = lib.mkForce (pkgs.linuxPackagesFor kernel);

    # Load the panel and MSM DRM modules in initrd so early boot logs and the
    # rescue console still appear on the panel before switch-root.
    initrd.kernelModules = [
      "panel-samsung-amb655x"
      "msm"
    ];

    # The panel is the only console, so put the kernel log on the virtual
    # terminal. As on capri there is no framebuffer handoff: the msm DRM driver
    # brings the panel up and fbcon attaches to it.
    kernelParams = [
      "console=tty0"
      "preempt=full"
      # Isolate GIC priority masking and PMU pseudo-NMI instability.
      "irqchip.gicv3_pseudo_nmi=0"
    ];
  };

  hardware.graphics = {
    enable = true;
    extraPackages = [ pkgs.qcom-va-driver ];
  };

  # The driver installs an msm alias for libva auto-detection.
  environment.systemPackages = with pkgs; [
    libva-utils
    vulkan-tools
    mesa-demos
    nvtop
    v4l-utils
  ];

  # Hide stock Android/firmware partitions from desktop volume managers.
  # Match the internal UFS controller, not dynamically assigned sdX names.
  services.udev.extraRules = ''
    SUBSYSTEM=="block", ENV{DEVTYPE}=="partition", KERNELS=="1d84000.ufshc", ENV{PARTNAME}!="userdata", ENV{UDISKS_IGNORE}="1"
    # Sample GPU load more frequently and keep a 441.6 MHz floor to prevent
    # paused-video / scroll micro-stutters at the 305 MHz minimum OPP.
    ACTION=="add", SUBSYSTEM=="devfreq", KERNEL=="3d00000.gpu", ATTR{polling_interval}="10", ATTR{min_freq}="441600000"
    # Keep Adreno A650 awake for 2s (instead of 66ms) to avoid GMU runtime
    # suspend/resume stalls between scroll events or when video is paused.
    ACTION=="add", SUBSYSTEM=="platform", KERNEL=="3d00000.gpu", ATTR{power/autosuspend_delay_ms}="2000"
  '';

  # U-Boot hands Linux the compiled mainline tree, not a vendor DTBO merge.
  hardware.deviceTree = {
    enable = true;
    name = "qcom/sm8250-oneplus-lemonades.dtb";
  };
}
