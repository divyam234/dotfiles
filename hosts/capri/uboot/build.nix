{ callPackage }:
let
  ubootTools = callPackage ../../../packages/uboot { };
  uboot = ubootTools.mkUBoot {
    boardName = "motorola-capri";
    boardConfig = ./capri.config;
    boardEnvironment = ./default.env;
    consoleInput = "serial,button-kbd";
    consoleOutput = "serial,vidconsole";
    prebootCommand = "echo Motorola Capri Power - diagnostics and recovery; echo Volume Up/Down to navigate - Power to select; echo Default NixOS boot in 6 seconds - press a key to stop";
    acmStartCommand = "setenv stdin usbacm && ";
    lateBootPolicy = true;
    extraPatches = [
      # Capri only.
      ./patches/0001-capri-board.patch
      ./patches/0003-uboot-capri-bootloader-command.patch
      ./patches/0004-uboot-pm6125-gpio-bias.patch
      ./patches/0005-spmi-write-timeout.patch
      ./patches/0006-capri-low-ddr-relocation.patch
    ];
    preConfigure = ''
      cp ${./capri.dts} dts/upstream/src/arm64/qcom/sm4250-motorola-capri-power.dts
      cp ${./capri-bootloader.c} arch/arm/mach-snapdragon/capri-bootloader.c
    '';
    postConfigure = ''
      # Keep the boot path read-only even though the source patch also
      # exposes optional filesystem/GPT write commands.
      cat >> .config <<'EOF'
      CONFIG_QCOM_PMIC_GPIO=y
      CONFIG_SUPPORT_RAW_INITRD=y
      # CONFIG_MMC_WRITE is not set
      # CONFIG_MMC_HW_PARTITIONING is not set
      # CONFIG_SUPPORT_EMMC_BOOT is not set
      # CONFIG_SUPPORT_EMMC_RPMB is not set
      # CONFIG_CMD_MMC_RPMB is not set
      # CONFIG_CMD_BKOPS_ENABLE is not set
      # CONFIG_USB_FUNCTION_FASTBOOT is not set
      # CONFIG_USB_FUNCTION_MASS_STORAGE is not set
      # CONFIG_USB_MASS_STORAGE is not set
      # CONFIG_DFU_MMC is not set
      # CONFIG_DFU_SCSI is not set
      EOF
    '';
  };

  bootImage = ubootTools.mkBootImage {
    name = "capri-uboot-android-v3-boot-image";
    inherit uboot;
    requiredOptions = [
      "MOTOROLA_CAPRI"
      "LINUX_KERNEL_IMAGE_HEADER"
      "POSITION_INDEPENDENT"
      "INIT_SP_RELATIVE"
      "MMC"
      "MMC_SDHCI_MSM"
      "SUPPORT_RAW_INITRD"
      "QCOM_PMIC_GPIO"
    ];
    forbiddenOptions = [
      "MMC_HW_PARTITIONING"
      "SUPPORT_EMMC_BOOT"
      "SUPPORT_EMMC_RPMB"
      "CMD_MMC_RPMB"
      "CMD_BKOPS_ENABLE"
      "USB_FUNCTION_FASTBOOT"
      "USB_FUNCTION_MASS_STORAGE"
      "ENV_IS_IN_MMC"
      "OF_OMIT_DTB"
    ];
    environmentEntries = [
      "bootdelay=-2"
      "bootmenu_delay=6"
      "bootcmd=bootmenu 6"
    ];
    boardChecks = ''
      test "$(fdtget -t x ${uboot}/u-boot.dtb / qcom,board-id)" = "500 b200"
      test "$(fdtget -t s ${uboot}/u-boot.dtb /gpio-keys/key-volume-up label)" = "Volume Up"
      test "$(fdtget -t x ${uboot}/u-boot.dtb /gpio-keys/key-volume-up linux,code)" = "73"
    '';
    imageArgs = "--header_version 3 --cmdline capri.uboot=extlinux";
    imageName = "boot-uboot-capri-v3.img";
    imageChecks = ''
      test "$(od -An -tu4 -j 40 -N 4 "$out/boot-uboot-capri-v3.img" | tr -d ' ')" = 3
    '';
  };
in
{
  inherit uboot bootImage;
}
