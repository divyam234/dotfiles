{
  buildLinux,
  buildPackages,
  fetchurl,
  lib,
  stdenv,
  features ? { },
  randstructSeed ? "",
  structuredExtraConfig ? { },
  ...
}@args:
let
  inherit (import ../../kernel/source.nix { inherit fetchurl; }) version src modDirVersion;

  series = lib.filter (line: line != "" && !(lib.hasPrefix "#" line)) (
    lib.splitString "\n" (builtins.readFile ./patches/series)
  );

  kernelPatches =
    map (name: {
      name = lib.removeSuffix ".patch" (baseNameOf name);
      patch = ./patches + "/${name}";
    }) series
    ++ [
      # Local, not upstream: this handset's qcom,board-id so ABL accepts the DTB.
      {
        name = "lemonades-board-id";
        patch = ./patches/local/0001-arm64-dts-lemonades-board-id.patch;
      }
      {
        name = "lemonades-stock-firmware-paths";
        patch = ./patches/local/0002-stock-firmware-paths.patch;
      }
      {
        name = "lemonades-bluetooth-address";
        patch = ./patches/local/0003-lemonades-bluetooth-address.patch;
      }
      {
        name = "lemonades-cpu7-opp";
        patch = ./patches/local/0004-lemonades-cpu7-opp.patch;
      }
      {
        name = "lemonades-defer-dsp-autoboot";
        patch = ./patches/local/0005-lemonades-defer-dsp-autoboot.patch;
      }
      {
        name = "qdsp6-handle-rejected-lpass-vote";
        patch = ./patches/local/0006-qdsp6-handle-rejected-lpass-vote.patch;
      }
      {
        name = "lemonades-wifi-mac";
        patch = ./patches/local/0007-lemonades-wifi-mac.patch;
      }
      {
        name = "lemonades-disable-big-cpu-idle";
        patch = ./patches/local/0008-lemonades-disable-big-cpu-idle.patch;
      }
    ];

  # System-wide options shared with the other Qualcomm handsets.
  nixosCommon = import ../../kernel/nixos.nix { inherit lib; };
  qualcommCommon = import ../../kernel/qualcomm.nix { inherit lib; };
  buildPhoneLinux = import ../../kernel {
    inherit
      lib
      stdenv
      buildLinux
      buildPackages
      ;
  };

  # Console, earlycon, pstore and simple framebuffer before any driver probes.
  baseSettings = with lib.kernel; {
    # Base arm64 + console/earlycon/pstore config for lemonades-linux (ABL boot.img v2)
    ARM64 = yes;
    BLK_DEV_INITRD = yes;
    RD_GZIP = yes;

    # SimpleDRM / SimpleFB for early panel output before DSI/DP probes
    SYSFB = yes;
    SYSFB_SIMPLEFB = yes;
    FRAMEBUFFER_CONSOLE = yes;
    FONTS = yes;
    FONT_8x16 = yes;
    FONT_TER16x32 = yes;
    SERIAL_EARLYCON = yes;

    # Console/logging
    PRINTK = yes;
    TTY = yes;

    # BTF is required by systemd BPF filesystem restrictions.
    DEBUG_INFO_NONE = no;
    DEBUG_INFO_DWARF5 = yes;
    DEBUG_INFO_BTF = yes;
    # Enable ARM64 ftrace trampolines for attaching BPF LSM programs.
    FUNCTION_TRACER = yes;
    DYNAMIC_FTRACE = yes;
    DYNAMIC_FTRACE_WITH_DIRECT_CALLS = yes;
    SYSTEM_TRUSTED_KEYS = freeform "\"\"";

  };

  # OnePlus 9R (lemonades / SM8250) support, built in because this kernel ships
  # without a /lib/modules tree.
  settings = with lib.kernel; {
    # OnePlus 9R (lemonades / SM8250) mainline config

    # PCIe-attached Wi-Fi/modem, Type-C PHY and virtual machine support.
    PCI = yes;
    PCI_MSI = yes;
    PCIEPORTBUS = yes;
    PCIE_QCOM = yes;
    USB_ULPI_BUS = yes;
    VIRTIO_MENU = yes;
    VIRTIO = yes;
    VHOST_MENU = yes;
    VIRTUALIZATION = yes;
    KVM = yes;
    SCSI_UFS_CRYPTO = yes;
    QCOM_INLINE_CRYPTO_ENGINE = yes;
    RESET_QCOM_AOSS = yes;
    REGULATOR_QCOM_SPMI = yes;
    DRM_MSM_DSI_7NM_PHY = yes;
    USB_CONFIGFS_F_FS = yes;

    # SM8250 SoC core: clocks, pinctrl, RPMh, SPMI, interconnects
    ARCH_QCOM = yes;
    ARM64_VA_BITS_48 = yes;
    SM_GCC_8250 = yes;
    SM_DISPCC_8250 = yes;
    SM_GPUCC_8250 = yes;
    SM_VIDEOCC_8250 = yes;
    SM_CAMCC_8250 = yes;
    QCOM_CLK_RPMH = yes;
    QCOM_RPMH = yes;
    QCOM_RPMHPD = yes;
    QCOM_COMMAND_DB = yes;
    REGULATOR_QCOM_RPMH = yes;
    HWSPINLOCK_QCOM = yes;
    SPMI_MSM_PMIC_ARB = yes;
    PINCTRL_MSM = yes;
    PINCTRL_SM8250 = yes;
    PINCTRL_SM8250_LPASS_LPI = yes;
    INTERCONNECT_QCOM_SM8250 = yes;
    INTERCONNECT_QCOM_OSM_L3 = yes;
    QCOM_OCMEM = no;
    # Keep the generic TZMem allocator; the new QCOMTEE driver selects SHM Bridge.
    QCOMTEE = no;
    QCOM_TZMEM_MODE_SHMBRIDGE = no;
    QCOM_PDR_HELPERS = yes;

    # PON keys (power / volume down)

    # Crash log retention across reboots (pstore / ramoops) + hardware watchdog

    # UFS storage + filesystems
    SCSI = yes;
    BLK_DEV_SD = yes;
    SCSI_UFSHCD = yes;
    SCSI_UFSHCD_PLATFORM = yes;
    SCSI_UFS_QCOM = yes;
    PHY_QCOM_QMP = yes;
    PHY_QCOM_QMP_UFS = yes;
    EXT4_FS = yes;
    F2FS_FS = yes;
    F2FS_FS_XATTR = yes;
    EROFS_FS = yes;
    EROFS_FS_ZIP = yes;
    EFI_PARTITION = yes;

    # USB 3.0 + OTG Dual-Role + Type-C + DisplayPort Alt-Mode + USB Gadget (NCM + ACM)
    PHY_QCOM_USB_HS = yes;
    PHY_QCOM_QMP_PCIE = yes;
    I2C_QCOM_GENI = yes;
    TYPEC_DP_ALTMODE = yes;
    TYPEC_MUX_FSA4480 = yes;
    PHY_QCOM_QMP_COMBO = yes;
    PHY_QCOM_QMP_USB = yes;
    USB = yes;
    USB_XHCI_HCD = yes;
    USB_DWC3_DUAL_ROLE = yes;
    USB_ROLE_SWITCH = yes;
    TYPEC = yes;
    TYPEC_TCPM = yes;
    USB_GADGET = yes;
    USB_LIBCOMPOSITE = yes;
    USB_CONFIGFS = yes;
    USB_CONFIGFS_ECM = yes;
    USB_CONFIGFS_ECM_SUBSET = yes;
    USB_CONFIGFS_ACM = yes;
    USB_ACM = yes;
    USB_SERIAL = yes;
    USB_SERIAL_CH341 = yes;
    USB_SERIAL_CP210X = yes;
    USB_SERIAL_FTDI_SIO = yes;
    CONFIGFS_FS = yes;

    # Display & Touch: full MSM DRM (DPU + DSI + DP + Adreno A650) + AMB655X + S3908
    DRM_MSM_DPU = yes;
    DRM_MSM_DSI = yes;
    DRM_MSM_DP = yes;
    DRM_PANEL_SAMSUNG_AMB655X = yes;
    TOUCHSCREEN_SYNAPTICS_S3908 = yes;
    DRM_AUX_HPD_BRIDGE = yes;
    BACKLIGHT_CLASS_DEVICE = yes;
    BACKLIGHT_PWM = yes;
    REGULATOR_QCOM_REFGEN = yes;

    # Hardware video decode/encode (Qualcomm Iris VPU for SM8250, built-in since no /lib/modules)
    MEDIA_SUPPORT = yes;
    MEDIA_PLATFORM_SUPPORT = yes;
    MEDIA_PLATFORM_DRIVERS = yes;
    V4L_MEM2MEM_DRIVERS = yes;
    VIDEO_DEV = yes;
    VIDEO_QCOM_IRIS = yes;
    VIDEO_QCOM_VENUS = no;

    # Battery / Power
    BATTERY_BQ27XXX = yes;
    BATTERY_BQ27XXX_I2C = yes;
    CHARGER_MPS_MP2650 = yes;

    # Serial / UART
    SERIAL_QCOM_GENI_CONSOLE = yes;

    # Remoteproc / Wi-Fi / Bluetooth (for Phase 3 bring-up)
    QCOM_RPROC_COMMON = yes;
    QCOM_MDT_LOADER = yes;
    QCOM_PIL_INFO = yes;
    QCOM_Q6V5_COMMON = yes;
    QCOM_Q6V5_PAS = yes;
    QRTR_MHI = yes;
    MHI_BUS = yes;
    MHI_SAHARA = yes;
    ATH11K = yes;
    ATH11K_PCI = yes;
    BT_HCIUART = yes;
    BT_HCIUART_SERDEV = yes;
    BT_HCIUART_QCA = yes;
    INPUT_EVDEV = yes;
    INPUT_UINPUT = yes;

    # Audio stack (QDSP6 + SoundWire + WCD938x)
    SOUND = yes;
    SND = yes;
    SND_SOC = yes;
    SND_SOC_QCOM_COMMON = yes;
    SND_SOC_QCOM_SDW = yes;
    SND_SOC_SM8250 = yes;
    SND_SOC_QDSP6 = yes;
    SND_SOC_QDSP6_CORE = yes;
    SND_SOC_QDSP6_AFE = yes;
    SND_SOC_QDSP6_AFE_DAI = yes;
    SND_SOC_QDSP6_AFE_CLOCKS = yes;
    SND_SOC_QDSP6_ADM = yes;
    SND_SOC_QDSP6_ROUTING = yes;
    SND_SOC_QDSP6_ASM = yes;
    SND_SOC_QDSP6_ASM_DAI = yes;
    SND_SOC_WCD938X = yes;
    SND_SOC_WCD938X_SDW = yes;
    CLK_GFM_LPASS_SM8250 = yes;
    SND_SOC_LPASS_MACRO_COMMON = yes;
    SND_SOC_LPASS_VA_MACRO = yes;
    SND_SOC_LPASS_WSA_MACRO = yes;
    SND_SOC_QDSP6_COMMON = yes;
    SND_SOC_QDSP6_APM = yes;
    SND_SOC_QDSP6_APM_DAI = yes;
    SND_SOC_QDSP6_APM_LPASS_DAI = yes;
    SND_SOC_QDSP6_PRM = yes;
    SND_SOC_QDSP6_PRM_LPASS_CLOCKS = yes;

    # Storage / compression / security
    BLK_DEV_DM = yes;
    EXT4_FS_POSIX_ACL = yes;
    EXT4_FS_SECURITY = yes;
    ZSTD_COMPRESS = yes;
    ZRAM_BACKEND_LZ4 = yes;
    SECURITY_LANDLOCK = yes;

    # Networking for Tailscale / VPN / Firewall (TUN + policy routing + nftables/iptables)
    TUN = yes;
    IP_ADVANCED_ROUTER = yes;
    IP_MULTIPLE_TABLES = yes;
    IPV6_MULTIPLE_TABLES = yes;
    NETFILTER = yes;
    NETFILTER_ADVANCED = yes;
    NF_CONNTRACK = yes;
    NF_NAT = yes;
    NF_TABLES = yes;
    NF_TABLES_INET = yes;
    NF_TABLES_IPV4 = yes;
    NF_TABLES_IPV6 = yes;
    NFT_CT = yes;
    NFT_MASQ = yes;
    NFT_NAT = yes;
    NFT_REJECT = yes;
    NFT_REJECT_IPV4 = yes;
    NFT_REJECT_IPV6 = yes;
    NFT_COMPAT = yes;
    NETFILTER_XTABLES = yes;
    NETFILTER_XT_NAT = yes;
    NETFILTER_XT_MARK = yes;
    NETFILTER_XT_CONNMARK = yes;
    IP_NF_IPTABLES = yes;
    IP_NF_IPTABLES_LEGACY = yes;
    IP_NF_FILTER = yes;
    IP_NF_NAT = yes;
    IP_NF_TARGET_MASQUERADE = yes;
    IP_NF_MANGLE = yes;
    IP6_NF_IPTABLES = yes;
    IP6_NF_IPTABLES_LEGACY = yes;
    IP6_NF_FILTER = yes;
    IP6_NF_NAT = yes;
    IP6_NF_TARGET_MASQUERADE = yes;
    IP6_NF_MANGLE = yes;

    # Remoteproc (ADSP / CDSP / MPSS) + FastRPC + PD Mapper + RMTFS
    RPMSG_QCOM_GLINK = yes;
    RPMSG_CHAR = yes;
    RPMSG_CTRL = yes;
    QCOM_Q6V5_MSS = yes;
    QCOM_PD_MAPPER = yes;
    QCOM_SOCINFO = yes;
    QRTR_TUN = yes;

    # Wi-Fi / Bluetooth QCA6390 power sequencing + PCIe MHI
    POWER_SEQUENCING = yes;
    POWER_SEQUENCING_QCOM_WCN = yes;
    MHI_BUS_PCI_GENERIC = yes;

    # External SDX55 5G modem (PCIe2/MHI): QMI control + IP_HW0 data netdev.
    # The kernel is built without a deployed module tree, so these are built in.
    # WWAN depends on (GNSS || GNSS=n); arm64 defconfig sets GNSS=m which would
    # force WWAN=m, so GNSS is disabled here (no GNSS driver is in use).
    GNSS = no;
    WWAN = yes;
    MHI_WWAN_CTRL = yes;
    MHI_NET = yes;
    RMNET = yes;

    # Audio LPASS pinctrl + Macros + WSA881X SoundWire speakers + SM8250 sound card
    SND_SOC_LPASS_RX_MACRO = yes;
    SND_SOC_LPASS_TX_MACRO = yes;
    SND_SOC_WSA881X = yes;
    SND_SOC_TFA987X = yes;
    SND_SOC_DMIC = yes;
    SND_SOC_HDMI_CODEC = yes;
    SND_USB_AUDIO = yes;
    SND_SOC_USB = yes;
    SND_SOC_QCOM_OFFLOAD_UTILS = yes;
    SND_SOC_QDSP6_USB = yes;

    # PMIC ADC5 / Thermal / Charger / QFPROM / SDAM / PDC reset
    QCOM_VADC_COMMON = yes;
    QCOM_SPMI_VADC = yes;
    QCOM_SPMI_ADC_TM5 = yes;
    NVMEM_QCOM_SEC_QFPROM = yes;
    RESET_QCOM_PDC = yes;

    # Droidloom Android cell runtime: private binderfs, PSI (lmkd), built-in veth
    # cell networking and DMA-BUF heaps are boot-time requirements; they must be
    # built in because this kernel ships without a /lib/modules tree.
    # Linux 7.4 replaces C Binder with Rust Binder, which includes binderfs.
    RUST = yes;
    ANDROID_BINDER_IPC_RUST = yes;
    PSI = yes;
    VETH = yes;
    DMABUF_HEAPS = yes;
    DMABUF_HEAPS_SYSTEM = yes;
    DMABUF_HEAPS_CMA = yes;

    # USB 3.0 Gigabit Ethernet (ASIX AX88179A, Realtek RTL8152/8153, CDC-NCM/ECM on USB-C hubs)
    USB_NET_DRIVERS = yes;
    USB_USBNET = yes;
    USB_NET_AX88179_178A = yes;
    USB_NET_CDCETHER = yes;
    USB_NET_CDC_NCM = yes;
    USB_RTL8152 = yes;

    # Incus (LXC containers + QEMU/KVM VMs, built-in since no /lib/modules tree)
    BRIDGE = yes;
    BRIDGE_NETFILTER = yes;
    MACVLAN = yes;
    MACVTAP = yes;
    IPVLAN = yes;
    VLAN_8021Q = yes;
    VXLAN = yes;
    DUMMY = yes;
    TAP = yes;
    NF_TABLES_BRIDGE = yes;
    NFT_FIB = yes;
    NFT_FIB_IPV4 = yes;
    NFT_FIB_IPV6 = yes;
    NFT_FIB_INET = yes;
    NFT_LIMIT = yes;
    NFT_LOG = yes;
    NETFILTER_XT_MATCH_CONNTRACK = yes;
    NETFILTER_XT_MATCH_COMMENT = yes;
    NETFILTER_XT_TARGET_CHECKSUM = yes;
    NETFILTER_XT_TARGET_MASQUERADE = yes;
    BTRFS_FS = yes;
    BTRFS_FS_POSIX_ACL = yes;
    DM_THIN_PROVISIONING = yes;
    SQUASHFS_XZ = yes;
    SQUASHFS_ZSTD = yes;
    SQUASHFS_LZ4 = yes;
    VHOST = yes;
    VHOST_NET = yes;
    VSOCKETS = yes;
    VHOST_VSOCK = yes;
    VIRTIO_VSOCKETS = yes;
    NET_CLS_CGROUP = yes;
    CGROUP_NET_PRIO = yes;
    PERSISTENT_KEYRINGS = yes;
    KEY_DH_OPERATIONS = yes;

    # --- Local deltas below this line are not upstream ---
    # Obvious screen console: virtual terminals plus DRM fbdev emulation, so the
    # RAM image's shell and kernel log are visible on the panel without a UART.
    VT = yes;
    VT_CONSOLE = yes;
    DRM_FBDEV_EMULATION = yes;
  };

in
buildPhoneLinux {
  pname = "linux-lemonades";
  inherit
    version
    src
    randstructSeed
    features
    ;
  kernelPatches = kernelPatches ++ (args.kernelPatches or [ ]);
  inherit modDirVersion;
  structuredExtraConfig =
    nixosCommon // qualcommCommon // baseSettings // settings // structuredExtraConfig;
  target = "Image";
  buildDTBs = true;
}
