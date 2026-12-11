{
  lib,
  pkgs,
  ...
}:
let
  # Monolithic SM8250 handset kernel: drivers are built in, so there is no
  # module tree and no initrd module discovery.
  kernel = pkgs.callPackage ../../packages/lemonades/kernel { };
in
{
  boot.kernelPackages = lib.mkForce (pkgs.linuxPackagesFor kernel);

  # The panel is the only console, so put the kernel log on the virtual
  # terminal. As on capri there is no framebuffer handoff: the built-in msm
  # DRM driver brings the panel up and fbcon attaches to it.
  boot.kernelParams = [
    "console=tty0"
    # Isolate GIC priority masking and PMU pseudo-NMI instability.
    "irqchip.gicv3_pseudo_nmi=0"
  ];

  # Native NixOS root in the former Android userdata partition.
  fileSystems."/" = {
    device = "/dev/disk/by-label/NIXOS_LEMONADES";
    fsType = "ext4";
  };

  fileSystems."/mnt/drive" = {
    device = "/dev/disk/by-uuid/ac2e4981-1234-40a9-80d0-f473eb1488ef";
    fsType = "ext4";
    options = [
      "nofail"
      "x-systemd.automount"
      "x-gvfs-show"
      "noatime"
    ];
  };

  # Hide stock Android/firmware partitions from desktop volume managers.
  # Match the internal UFS controller, not dynamically assigned sdX names.
  services.udev.extraRules = ''
    SUBSYSTEM=="block", ENV{DEVTYPE}=="partition", KERNELS=="1d84000.ufshc", ENV{PARTNAME}!="userdata", ENV{UDISKS_IGNORE}="1"
    # Sample GPU load more frequently for responsive dynamic scaling.
    ACTION=="add", SUBSYSTEM=="devfreq", KERNEL=="3d00000.gpu", ATTR{polling_interval}="20"
  '';

  # U-Boot hands Linux the compiled mainline tree, not a vendor DTBO merge.
  hardware.deviceTree = {
    enable = true;
    name = "qcom/sm8250-oneplus-lemonades.dtb";
  };
}
