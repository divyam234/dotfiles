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
  imports = [ ./stability.nix ];
  boot.kernelPackages = lib.mkForce (pkgs.linuxPackagesFor kernel);

  # The panel is the only console, so put the kernel log on the virtual
  # terminal. As on capri there is no framebuffer handoff: the built-in msm
  # DRM driver brings the panel up and fbcon attaches to it.
  boot.kernelParams = [
    "console=tty0"
    # Allow backtraces even when a CPU has masked normal interrupts.
    "irqchip.gicv3_pseudo_nmi=1"
    # Avoid excessive IOVA alignment for large Iris decoder buffers.
    "iommu.max_align_shift=9"
  ];

  # Native NixOS root in the former Android userdata partition.
  fileSystems."/" = {
    device = "/dev/disk/by-label/NIXOS_LEMONADES";
    fsType = "ext4";
  };

  # Hide stock Android/firmware partitions from desktop volume managers.
  # Match the internal UFS controller, not dynamically assigned sdX names.
  services.udev.extraRules = ''
    SUBSYSTEM=="block", ENV{DEVTYPE}=="partition", KERNELS=="1d84000.ufshc", ENV{PARTNAME}!="userdata", ENV{UDISKS_IGNORE}="1"
  '';

  # U-Boot hands Linux the compiled mainline tree, not a vendor DTBO merge.
  hardware.deviceTree = {
    enable = true;
    name = "qcom/sm8250-oneplus-lemonades.dtb";
  };
}
