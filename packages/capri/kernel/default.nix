{
  buildLinux,
  fetchFromGitHub,
  lib,
  features ? { },
  randstructSeed ? "",
  structuredExtraConfig ? { },
  ...
}@args:
let
  source = fetchFromGitHub {
    owner = "divyam234";
    repo = "capri-linux";
    rev = "876688ad3e8676eb7bf22fdaa2d68b86e2098e48";
    hash = "sha256-shxyFkQZOCi0++c3Ca/WjnTaBU6nwytlf7LjHRDWJgM=";
  };

  # System-wide options shared with the other Qualcomm handsets.
  nixosCommon = import ../../kernel/nixos.nix { inherit lib; };

  # Capri hardware: SM4250, PMI632, eMMC and the Novatek panel.
  deviceSettings = with lib.kernel; {
    ARM64_VA_BITS_39 = yes;
    NR_CPUS = lib.mkForce (freeform "8");
    RELOCATABLE = yes;
    LOCALVERSION = freeform "-capri";
    LOCALVERSION_AUTO = no;
    CHARGER_QCOM_SMB2 = yes;
    BATTERY_QCOM_QG = yes;
    NVMEM_SPMI_SDAM = yes;
    DRM_MSM = yes;
    DRM_MSM_DSI_14NM_PHY = yes;
    DRM_PANEL_MOTOROLA_CAPRI_DJN = yes;
    BACKLIGHT_CLASS_DEVICE = yes;
    TOUCHSCREEN_NOVATEK_CAPRI = yes;
    INPUT_PM8941_PWRKEY = yes;

    # Root storage and its clocks, regulators, interconnect and IOMMU.
    MMC = yes;
    RPMB = yes;
    MMC_BLOCK = yes;
    MMC_SDHCI = yes;
    MMC_SDHCI_PLTFM = yes;
    MMC_SDHCI_MSM = yes;
    CMA_SIZE_MBYTES = freeform "32";
    PINCTRL_SM6115 = yes;
    PINCTRL_QCOM_SPMI_PMIC = yes;
    SPMI = yes;
    MFD_QCOM_RPM = yes;
    MFD_SPMI_PMIC = yes;
    REGULATOR_QCOM_SMD_RPM = yes;
    REGULATOR_QCOM_SPMI = yes;
    REGULATOR_QCOM_USB_VBUS = yes;
    QCOM_LLCC = yes;
    QCOM_OCMEM = yes;
    QCOM_CLK_RPM = yes;
    QCOM_CLK_SMD_RPM = yes;
    SM_GCC_6115 = yes;
    SM_DISPCC_6115 = yes;
    SM_GPUCC_6115 = yes;
    INTERCONNECT_QCOM = yes;
    INTERCONNECT_QCOM_SM6115 = yes;
    ARM_SMMU = yes;
    ARM_SMMU_DISABLE_BYPASS_BY_DEFAULT = no;
    QCOM_IOMMU = yes;
    QCOM_SMEM = yes;
    QCOM_SMD_RPM = yes;
    QCOM_SMP2P = yes;
    QCOM_RPMPD = yes;
    QCOM_GENI_SE = yes;
    HWSPINLOCK_QCOM = yes;
    QCOM_APCS_IPC = yes;
    QCOM_IPCC = yes;
    QCOM_PDC = yes;
    QCOM_BAM_DMA = yes;
    QCOM_GPI_DMA = yes;
    QCOM_TSENS = yes;
    QCOM_SPMI_TEMP_ALARM = yes;
    QCOM_SPMI_ADC5 = yes;
    QCOM_WDT = yes;
    POWER_RESET_MSM = yes;
    POWER_RESET_QCOM_PON = yes;
    SYSCON_REBOOT_MODE = yes;
    RTC_DRV_PM8XXX = yes;

    # Keep USB gadget support available before loading modules.
    USB_DWC3 = yes;
    USB_DWC3_QCOM = yes;
    TYPEC_QCOM_PMIC = yes;
    PHY_QCOM_QUSB2 = yes;
    PHY_QCOM_USB_SNPS_FEMTO_V2 = yes;

    # Wi-Fi remoteproc startup remains controlled by the host services.
    QRTR = yes;
    QRTR_SMD = yes;
    ATH10K = module;
    ATH10K_SNOC = module;
    REMOTEPROC = yes;
    QCOM_Q6V5_PAS = module;
    QCOM_SYSMON = yes;
    RPMSG_QCOM_GLINK_RPM = yes;
    RPMSG_QCOM_GLINK_SMEM = yes;
    RPMSG_QCOM_SMD = yes;
    QCOM_AOSS_QMP = yes;
    QCOM_RMTFS_MEM = yes;
    QCOM_PD_MAPPER = no;

    # Retain Capri's downstream audio hardware support.
    PINCTRL_LPASS_LPI = yes;
    PINCTRL_SM4250_LPASS_LPI = yes;
    QCOM_FASTRPC = yes;
    QCOM_APR = yes;
    SND_SOC_QCOM = yes;
    SND_SOC_CAPRI = yes;
    SND_SOC_AW882XX_CAPRI = yes;
  };

  kernel = buildLinux {
    pname = "linux-capri";
    version = "7.4-rc5";
    modDirVersion = "7.4.0-rc5-capri";
    src = source;
    # Start from the tested Capri device defconfig, not all ARM64 platforms.
    # NixOS common options and hardware overrides are layered on top.
    defconfig = "motorola_capri_defconfig";
    # Nixpkgs' generic common config pulls in drivers for unrelated SoCs.
    # Use explicit boot, systemd, filesystem and Capri settings instead.
    enableCommonConfig = false;
    # Do not auto-enable every optional hardware driver as a module.
    # Keep explicitly selected Capri modules and their Kconfig dependencies.
    autoModules = false;
    ignoreConfigErrors = false;
    structuredExtraConfig = nixosCommon // deviceSettings // structuredExtraConfig;
    # Board support and the assistant button are already in the pinned source.
    kernelPatches = args.kernelPatches or [ ];
    inherit randstructSeed;
    features = features // {
      efiBootStub = true;
    };
    target = "Image";
    buildDTBs = true;
  };
in
kernel
