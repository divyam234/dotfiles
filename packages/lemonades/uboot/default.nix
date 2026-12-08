{ callPackage }:
let
  uboot = (callPackage ../../uboot { }).mkUBoot {
    boardName = "lemonades";
    boardConfig = ./lemonades.config;
    boardEnvironment = ./default.env;
    consoleInput = "button-kbd";
    consoleOutput = "vidconsole";
    menuTitle = "OnePlus 9R - NixOS";
    extraPatches = [
      # Found while bringing up lemonades; kept per device.
      ../patches/0001-lemonades-board.patch
      ../patches/0002-lemonades-command-db.patch
      ../patches/0003-pm8150-gpio.patch
      ../patches/0004-spmi-gpio-reserved-ranges.patch
      ../patches/0005-spmi-single-byte-count.patch
      ../patches/0006-spmi-msm-write-opcode.patch
      ../patches/0007-button-keyboard-press-release.patch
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

  bootImage = (callPackage ../../uboot { }).mkBootImage {
    name = "lemonades-uboot-boot-image";
    inherit uboot;
    requiredOptions = [
      "ONEPLUS_LEMONADES"
      "QCOM_ABL_MEMORY_HANDOFF"
      "SCSI"
      "UFS"
      "UFS_QCOM"
      "PHY_QCOM_QMP_UFS"
      "BUTTON_REMAP_PHONE_KEYS"
      "USB"
      "USB_GADGET_DOWNLOAD"
      "USB_FUNCTION_ACM"
      "SYSRESET_QCOM_PSHOLD"
      "PANIC_HANG"
    ];
    forbiddenOptions = [
      "MMC"
      "CMD_EXT4_WRITE"
      "CMD_GPT"
      "CMD_UFS"
      "USB_XHCI_HCD"
      "CMD_USB"
      "CMD_USB_MASS_STORAGE"
    ];
    environmentEntries = [
      "boot_targets=scsi"
      "bootmeths=extlinux"
      "bootmenu_0=Boot NixOS generations=bootflow scan -lb scsi0:0x18"
      "bootmenu_1=Enable USB serial console=run serial_gadget"
      "serial_gadget=echo Open the USB serial port on the host"
    ];
    boardChecks = ''
      test "$(fdtget -t s ${uboot}/u-boot.dtb / compatible)" = "oneplus,lemonades qcom,sm8250"
      test "$(fdtget -t x ${uboot}/u-boot.dtb / qcom,board-id)" = "10008 0"
      test "$(fdtget -t x ${uboot}/u-boot.dtb /reserved-memory/memory@80b00000 reg)" = "0 80b00000 0 cd00000"
      test "$(fdtget -t s ${uboot}/u-boot.dtb /soc@0/ufshc@1d84000 status)" = "okay"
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
