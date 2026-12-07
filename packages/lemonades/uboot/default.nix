{
  callPackage,
  buildPackages,
  cpio,
  dtc,
  gzip,
  runCommand,
}:
let
  uboot = (callPackage ../../uboot { }).mkUBoot {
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
      cp ${./default.env} board/qualcomm/lemonades.env
      cp ${./lemonades-board.c} arch/arm/mach-snapdragon/lemonades-board.c
      cp ${./lemonades.config} board/qualcomm/lemonades.config
      cp ${./lemonades.dts} dts/upstream/src/arm64/qcom/sm8250-oneplus-lemonades-uboot.dts
      cp ${../../uboot/phone-generation-menu.h} boot/phone-generation-menu.h
    '';
    postConfigure = ''
      make lemonades.config
      make olddefconfig
    '';
    filesToInstall = [
      "u-boot.bin"
      "u-boot.dtb"
      "u-boot.map"
      "u-boot"
      ".config"
    ];
  };

  bootImage =
    runCommand "lemonades-uboot-boot-image"
      {
        nativeBuildInputs = [
          buildPackages.android-tools
          cpio
          dtc
          gzip
        ];
        passthru = { inherit uboot; };
      }
      ''
        set -euo pipefail

        # NixOS boots from the internal UFS through extlinux; the bootloader
        # itself never writes to storage.
        for option in \
          ARM64 ONEPLUS_LEMONADES QCOM_ABL_MEMORY_HANDOFF OF_SEPARATE OF_BOARD \
          SAVE_PREV_BL_FDT_ADDR BOOTSTD BOOTMETH_EXTLINUX \
          CMD_BOOTFLOW CMD_BOOTFLOW_FULL CMD_BOOTMENU CMD_BOOTI \
          SCSI UFS UFS_QCOM PHY_QCOM_QMP_UFS \
          FS_EXT4 CMD_EXT4 PARTITION_UUIDS \
          BUTTON_GPIO BUTTON_KEYBOARD BUTTON_REMAP_PHONE_KEYS \
          USB USB_GADGET_DOWNLOAD USB_FUNCTION_ACM \
          SYSRESET_QCOM_PSHOLD ENV_IS_NOWHERE PANIC_HANG; do
          grep -qx "CONFIG_''${option}=y" ${uboot}/.config
        done
        for option in \
          MMC MMC_WRITE EXT4_WRITE CMD_EXT4_WRITE FAT_WRITE CMD_GPT \
          CMD_SAVEENV CMD_ERASEENV FASTBOOT_FLASH DFU CMD_UFS \
          USB_XHCI_HCD EFI_LOADER CMD_USB CMD_USB_MASS_STORAGE; do
          if grep -qx "CONFIG_''${option}=y" ${uboot}/.config; then
            echo "Unsafe U-Boot configuration: ''${option}" >&2
            exit 1
          fi
        done
        if grep -Eq '^CONFIG_ENV_IS_IN_[A-Z_]+=y$' ${uboot}/.config; then
          echo "U-Boot must not persist its environment to storage" >&2
          exit 1
        fi

        # One visible countdown, then the generation menu.
        for entry in \
          'bootdelay=-2' \
          'bootmenu_delay=6' \
          'bootcmd=bootmenu 6' \
          'menucmd=bootmenu -1' \
          'boot_targets=scsi' \
          'bootmeths=extlinux' \
          'bootmenu_0=Boot NixOS generations=bootflow scan -alb' \
          'bootmenu_1=Enable USB serial console=run serial_gadget' \
          'serial_gadget=echo Open the USB serial port on the host'; do
          grep -aFq "$entry" ${uboot}/u-boot.bin
        done

        test "$(fdtget -t s ${uboot}/u-boot.dtb / compatible)" = "oneplus,lemonades qcom,sm8250"
        test "$(fdtget -t x ${uboot}/u-boot.dtb / qcom,board-id)" = "10008 0"
        test "$(fdtget -t x ${uboot}/u-boot.dtb /reserved-memory/memory@80b00000 reg)" = "0 80b00000 0 cd00000"
        test "$(fdtget -t s ${uboot}/u-boot.dtb /soc@0/ufshc@1d84000 status)" = "okay"
        grep -aqF 'APSS watchdog' ${uboot}/u-boot.bin

        mkdir -p "$out"
        printf "%s" "" | cpio -o -H newc 2>/dev/null | gzip -n > empty-initramfs.gz

        # U-Boot is the kernel slot. No --os_version/--os_patch_level: ABL
        # compares that patch level with its rollback index and refuses the
        # image while still answering "Booting OKAY" first.
        #
        # --dtb is the handset's own vendor DTB set (boot_a dtb section). ABL
        # matches the boot image against qcom,msm-id/qcom,board-id before it
        # jumps and drops back to its fastboot prompt when nothing matches.
        mkbootimg --header_version 2 --pagesize 4096 --base 0 \
          --kernel_offset 0x8000 --ramdisk_offset 0x01000000 \
          --tags_offset 0x100 --dtb_offset 0x01f00000 \
          --kernel ${uboot}/u-boot.bin \
          --ramdisk empty-initramfs.gz \
          --dtb ${./vendor-dtbs.bin} \
          --output "$out/boot-uboot-lemonades.img"

        test "$(head -c 8 "$out/boot-uboot-lemonades.img")" = "ANDROID!"
        test "$(od -An -tu4 -j 40 -N 4 "$out/boot-uboot-lemonades.img" | tr -d ' ')" = 2
        test "$(od -An -tu4 -j 44 -N 4 "$out/boot-uboot-lemonades.img" | tr -d ' ')" = 0
        test "$(od -An -tu4 -j 1648 -N 4 "$out/boot-uboot-lemonades.img" | tr -d ' ')" = 1428199
        (cd "$out" && sha256sum boot-uboot-lemonades.img > SHA256SUMS)
        ln -s ${uboot}/u-boot.bin "$out/u-boot.bin"
        ln -s ${uboot}/u-boot.dtb "$out/u-boot.dtb"
      '';
in
{
  inherit uboot bootImage;
}
