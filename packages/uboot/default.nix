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
  ];
in
{
  mkUBoot =
    {
      defconfig ? "qcom_defconfig",
      # Device-only patches, applied after the shared set.
      extraPatches ? [ ],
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
        preConfigure
        postConfigure
        buildFlags
        filesToInstall
        ;
      extraPatches = sharedPatches ++ extraPatches;
      nativeBuildInputs = [
        bison
        flex
        gnutls
        openssl
        xxd
      ];
    };
}
