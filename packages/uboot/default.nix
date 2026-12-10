# Shared U-Boot build for the Qualcomm phones in this repository.
#
# Both devices use the same upstream revision, defconfig and host tools, so
# only the board data (patches, DTS, env, config fragment, commands) differs.
# Device packages call:
#
#   (callPackage ../../uboot { }).mkUBoot { ... }
#
{
  bison,
  buildPackages,
  cpio,
  dtc,
  gzip,
  lib,
  runCommand,
  buildUBoot,
  fetchFromGitHub,
  flex,
  gnutls,
  openssl,
  xxd,
}:
let
  # Qualcomm/U-Boot fixes that are not board-specific. Every board gets these;
  # device packages only list their own patches.
  sharedPatches = [
    ./patches/0001-arm64-save-prev-bl-fdt.patch
    ./patches/0002-snapdragon-abl-memory-handoff.patch
    ./patches/0003-simplefb-memory-region-and-mmu.patch
    ./patches/0004-mmc-write-protect-guard.patch
    ./patches/0005-boot-pxe-phone-generation-menu.patch
    ./patches/0006-cmd-bootmenu-return-to-menu.patch
    ./patches/0007-boot-bootflow-explicit-partition.patch
    ./patches/0008-phone-boot-safety.patch
  ];
  # Common board fragment and read-only extlinux policy. Capri applies the
  # latter after its board fragment, preserving its existing Kconfig sequence.
  commonConfig = ''
    CONFIG_OF_SEPARATE=y
    # CONFIG_OF_OMIT_DTB is not set
    # CONFIG_OF_UPSTREAM_BUILD_VENDOR is not set
    CONFIG_SYS_MALLOC_LEN=0x800000
    CONFIG_SYS_MALLOC_F_LEN=0x10000
    # NixOS extlinux APPEND lines can exceed the default 512-byte buffer.
    CONFIG_SYS_CBSIZE=2048
    CONFIG_ENV_USE_DEFAULT_ENV_TEXT_FILE=y
    CONFIG_ENV_IS_NOWHERE=y
    # CONFIG_REQUIRE_SERIAL_CONSOLE is not set
    CONFIG_PANIC_HANG=y
    CONFIG_CMD_PAUSE=y
    CONFIG_HUSH_PARSER=y
    CONFIG_BUTTON_REMAP_PHONE_KEYS=y
    CONFIG_CMD_PART=y
    CONFIG_CMD_FS_GENERIC=y
    # CONFIG_MSM_SERIAL is not set
    # CONFIG_MSM_GENI_SERIAL is not set
    # CONFIG_CMD_UFS is not set
    # CONFIG_CMD_USB is not set
    # CONFIG_USB_XHCI_HCD is not set
  '';
  usbSerialConfig = ''
    CONFIG_USB_GADGET_DOWNLOAD=y
    CONFIG_USB_FUNCTION_ACM=y
    CONFIG_USB_GADGET_VENDOR_NUM=0x0525
    CONFIG_USB_GADGET_PRODUCT_NUM=0xa4a7
  '';
  bootPolicy = ''
    CONFIG_BOOTSTD=y
    CONFIG_BOOTMETH_EXTLINUX=y
    CONFIG_CMD_BOOTFLOW=y
    CONFIG_CMD_BOOTFLOW_FULL=y
    CONFIG_CMD_BOOTMENU=y
    CONFIG_BUTTON_GPIO=y
    CONFIG_CMD_BOOTI=y
    CONFIG_CMD_EXT4=y
    CONFIG_FS_EXT4=y
    # CONFIG_FAT_WRITE is not set
    # CONFIG_EXT4_WRITE is not set
    # CONFIG_CMD_EXT4_WRITE is not set
    # CONFIG_CMD_GPT is not set
    # CONFIG_CMD_SAVEENV is not set
    # CONFIG_CMD_ERASEENV is not set
    # CONFIG_FASTBOOT_FLASH is not set
    # CONFIG_CMD_WRITE is not set
    # CONFIG_CMD_SCSI is not set
    # CONFIG_CMD_USB_MASS_STORAGE is not set
    # CONFIG_DFU is not set
    # CONFIG_CMD_DFU is not set
    # CONFIG_EFI_LOADER is not set
    # CONFIG_CMD_BOOTEFI is not set
  '';
  commonEnvironment = ''
    menucmd=bootmenu -1
    bootmeths=extlinux
    button_cmd_0_name=Volume Down
    button_cmd_0=run menucmd
  '';
in
{
  mkUBoot =
    {
      defconfig ? "qcom_defconfig",
      # Device-only patches, applied after the shared set.
      extraPatches ? [ ],
      boardName,
      boardConfig,
      boardEnvironment,
      consoleInput,
      consoleOutput,
      prebootCommand,
      usbSerial ? true,
      acmStartCommand ? "",
      lateBootPolicy ? false,
      preConfigure ? "",
      postConfigure ? "",
      buildFlags ? [
        "u-boot.bin"
        "u-boot.dtb"
        "binary_size_check"
        "init_sp_bss_offset_check"
      ],
      filesToInstall ? [
        "u-boot.bin"
        "u-boot.dtb"
        ".config"
      ],
    }:
    buildUBoot {
      version = "2026.07";
      src = fetchFromGitHub {
        owner = "u-boot";
        repo = "u-boot";
        rev = "ece349ade2973e220f524ce59e59711cc919263f";
        hash = "sha256-MJf4+MifD7Bzb2Fz11lIgFOaiAPgSbFnbM0Q3k5xWwQ=";
      };
      inherit
        defconfig
        buildFlags
        filesToInstall
        ;
      preConfigure = ''
        cp ${./phone-generation-menu.h} boot/phone-generation-menu.h
        cat ${
          builtins.toFile "phone.config" (
            commonConfig
            + lib.optionalString usbSerial usbSerialConfig
            + lib.optionalString (!lateBootPolicy) bootPolicy
          )
        } ${boardConfig} > board/qualcomm/${boardName}.config
        cat ${
          builtins.toFile "phone.env" (
            commonEnvironment
            + ''
              stdin=${consoleInput}
              stdout=${consoleOutput}
              stderr=${consoleOutput}
              preboot=${prebootCommand}
            ''
            + lib.optionalString usbSerial ''
              bootmenu_1=Enable USB serial console=run serial_gadget
              serial_gadget=echo Open the USB serial port on the host; ${acmStartCommand}setenv stdin ${consoleInput},usbacm && setenv stdout ${consoleOutput},usbacm && setenv stderr ${consoleOutput},usbacm && echo USB serial console enabled
            ''
          )
        } ${boardEnvironment} > board/qualcomm/${boardName}.env
      ''
      + preConfigure;
      postConfigure = ''
        make ${boardName}.config
        ${lib.optionalString lateBootPolicy ''
          cat ${builtins.toFile "phone-boot-policy.config" bootPolicy} >> .config
        ''}
        ${postConfigure}
        make olddefconfig
      '';
      extraPatches = sharedPatches ++ extraPatches;
      patchFlags = [
        "-p1"
        "--fuzz=0"
      ];
      nativeBuildInputs = [
        bison
        flex
        gnutls
        openssl
        xxd
      ];
    };
  mkBootImage =
    {
      name,
      uboot,
      phoneMenu ? true,
      requiredOptions ? [ ],
      forbiddenOptions ? [ ],
      environmentEntries ? [ ],
      boardChecks ? "",
      imageArgs,
      imageName,
      imageChecks ? "",
    }:
    runCommand name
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
        for option in ARM64 OF_SEPARATE OF_BOARD SAVE_PREV_BL_FDT_ADDR QCOM_ABL_MEMORY_HANDOFF OF_BOARD_SETUP \
          BOOTSTD BOOTMETH_EXTLINUX CMD_BOOTFLOW CMD_BOOTFLOW_FULL \
          CMD_BOOTMENU CMD_BOOTI BUTTON_GPIO BUTTON_KEYBOARD \
          FS_EXT4 CMD_EXT4 PARTITION_UUIDS ENV_IS_NOWHERE \
          ${lib.optionalString phoneMenu "QCOM_PHONE_MENU"} ${lib.escapeShellArgs requiredOptions}; do
          grep -qx "CONFIG_''${option}=y" ${uboot}/.config
        done
        grep -qx 'CONFIG_SYS_CBSIZE=2048' ${uboot}/.config
        for option in MMC_WRITE FAT_WRITE EXT4_WRITE CMD_SAVEENV CMD_ERASEENV CMD_WRITE CMD_SCSI \
          FASTBOOT_FLASH DFU EFI_LOADER CMD_BOOTEFI ${lib.escapeShellArgs forbiddenOptions}; do
          if grep -qx "CONFIG_''${option}=y" ${uboot}/.config; then
            echo "Unsafe U-Boot configuration: ''${option}" >&2
            exit 1
          fi
        done
        if grep -Eq '^CONFIG_ENV_IS_IN_[A-Z_]+=y$' ${uboot}/.config; then
          echo "U-Boot must not persist its environment to storage" >&2
          exit 1
        fi
        for entry in 'menucmd=bootmenu -1' ${lib.escapeShellArgs environmentEntries}; do
          grep -aFq "$entry" ${uboot}/u-boot.bin
        done
        ${boardChecks}
        mkdir -p "$out"
        printf "%s" "" | cpio -o -H newc 2>/dev/null | gzip -n > empty-initramfs.gz
        mkbootimg ${imageArgs} \
          --kernel ${uboot}/u-boot.bin \
          --ramdisk empty-initramfs.gz \
          --output "$out/${imageName}"
        test "$(head -c 8 "$out/${imageName}")" = "ANDROID!"
        ${imageChecks}
        ln -s ${uboot}/u-boot.bin "$out/u-boot.bin"
        ln -s ${uboot}/u-boot.dtb "$out/u-boot.dtb"
      '';
}
