{ callPackage }:
let
  ubootTools = callPackage ../../../packages/uboot { };
  uboot = ubootTools.mkUBoot {
    boardName = "lemonades";
    boardConfig = ./lemonades.config;
    boardEnvironment = ./default.env;
    consoleInput = "serial,button-kbd";
    consoleOutput = "serial,vidconsole";
    prebootCommand = "echo OnePlus 9R - NixOS; echo Read-only UFS boot; echo Volume Up/Down to navigate - Power to select; echo Default NixOS boot in 6 seconds - press a key to stop";
    usbSerial = false;
    extraPatches = [
      # Found while bringing up lemonades; kept per device.
      ./patches/0001-lemonades-board.patch
      ./patches/0002-lemonades-command-db.patch
      ./patches/0003-pm8150-gpio.patch
      ./patches/0004-spmi-gpio-reserved-ranges.patch
      ./patches/0005-spmi-single-byte-count.patch
      ./patches/0006-spmi-msm-write-opcode.patch
      ./patches/0007-button-keyboard-press-release.patch
      ./patches/0008-lemonades-low-ddr-relocation.patch
    ];
    preConfigure = ''
      cp ${./lemonades-board.c} arch/arm/mach-snapdragon/lemonades-board.c
      cp ${./lemonades.dts} dts/upstream/src/arm64/qcom/sm8250-oneplus-lemonades-uboot.dts
    '';
    filesToInstall = [
      "u-boot.bin"
      "u-boot.dtb"
      "u-boot.map"
      "u-boot"
      ".config"
    ];
  };

  bootImage = ubootTools.mkBootImage {
    name = "lemonades-uboot-boot-image";
    inherit uboot;
    requiredOptions = [
      "ONEPLUS_LEMONADES"
      "QCOM_ABL_MEMORY_HANDOFF"
      "SCSI"
      "UFS"
      "UFS_QCOM"
      "PHY_QCOM_QMP_UFS"
      "IOMMU"
      "QCOM_HYP_SMMU"
      "BUTTON_REMAP_PHONE_KEYS"
      "SYSRESET_QCOM_PSHOLD"
      "PANIC_HANG"
    ];
    forbiddenOptions = [
      "MMC"
      "FASTBOOT"
      "CMD_FASTBOOT"
      "USB_FUNCTION_FASTBOOT"
      "USB_FUNCTION_MASS_STORAGE"
      "USB"
      "USB_GADGET"
      "USB_GADGET_DOWNLOAD"
      "USB_FUNCTION_ACM"
      "USB_DWC3_GADGET"
      "CMD_EXT4_WRITE"
      "CMD_GPT"
      "CMD_UFS"
      "USB_XHCI_HCD"
      "CMD_USB"
      "CMD_USB_MASS_STORAGE"
    ];
    environmentEntries = [
      "bootdelay=-2"
      "bootmenu_delay=6"
      "bootcmd=bootmenu 6"
      "phone_boot_buffers_ok=no"
      "boot_targets=scsi"
      "bootmeths=extlinux"
      "bootmenu_0=Boot NixOS generations=if test"
      "bootmenu_1=Board and RAM information=bdinfo; pause"
      "bootmenu_2=Restart phone=reset"
    ];
    boardChecks = ''
      if grep -q '^CONFIG_FASTBOOT_BUF_SIZE=' ${uboot}/.config; then
        echo "Unexpected fastboot buffer allocation" >&2
        exit 1
      fi
      test "$(fdtget -t s ${uboot}/u-boot.dtb / compatible)" = "oneplus,lemonades qcom,sm8250"
      test "$(fdtget -t x ${uboot}/u-boot.dtb / qcom,board-id)" = "10008 0"
      test "$(fdtget -t x ${uboot}/u-boot.dtb /reserved-memory/memory@80b00000 reg)" = "0 80b00000 0 cd00000"
      test "$(fdtget -t s ${uboot}/u-boot.dtb /soc@0/ufshc@1d84000 status)" = "okay"
      test "$(fdtget -t s ${uboot}/u-boot.dtb /soc@0/iommu@15000000 status)" = "okay"
      smmu=$(fdtget -t x ${uboot}/u-boot.dtb /soc@0/iommu@15000000 phandle)
      test "$(fdtget -t x ${uboot}/u-boot.dtb /soc@0/ufshc@1d84000 iommus)" = "$smmu e0 0 $smmu 4e0 0"
      grep -aqF 'APSS watchdog' ${uboot}/u-boot.bin
    '';
    # ABL expects its matching vendor DTB set and no OS patch level.
    imageArgs = "--header_version 2 --pagesize 4096 --base 0  --kernel_offset 0x8000 --ramdisk_offset 0x01000000  --tags_offset 0x100 --dtb_offset 0x01f00000  --dtb ${./vendor-dtbs.bin}";
    imageName = "boot-uboot-lemonades.img";
    imageChecks = ''
      test "$(od -An -tu4 -j 40 -N 4 "$out/boot-uboot-lemonades.img" | tr -d ' ')" = 2
      test "$(od -An -tu4 -j 44 -N 4 "$out/boot-uboot-lemonades.img" | tr -d ' ')" = 0
      test "$(od -An -tu4 -j 1648 -N 4 "$out/boot-uboot-lemonades.img" | tr -d ' ')" = 1428199
      (cd "$out" && sha256sum boot-uboot-lemonades.img > SHA256SUMS)
    '';
  };
in
{
  inherit uboot bootImage;
}
