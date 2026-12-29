{
  lib,
  stdenv,
  fetchurl,
  meson,
  ninja,
  pkg-config,
  glslang,
  libva,
  libdrm,
  libglvnd,
  libgbm,
  vulkan-headers,
  vulkan-loader,
}:

stdenv.mkDerivation {
  pname = "qcom-va-driver";
  version = "1.2.0";

  src = fetchurl {
    url = "https://github.com/radxa-pkg/qcom-va-driver/archive/38b59e5ed90dc64520ac550f05f6230e48d9f441.tar.gz";
    hash = "sha256-TUHbdZWO+JvsnsrW519pNNNpNteNgTh50NJz4OTFyM4=";
  };

  patches = [
    ./gen1-encoder.patch
    ./encoder-rate-controls.patch
    ./async-gpu-copy.patch
    ./capture-pool-clamp.patch
  ];

  strictDeps = true;

  nativeBuildInputs = [
    meson
    ninja
    pkg-config
    glslang
  ];

  buildInputs = [
    libva
    libdrm
    libglvnd
    libgbm
    vulkan-headers
    vulkan-loader
  ];

  # Match the Debian release: GPU copy and Vulkan VPP, without the
  # separately downloaded Hexagon SDK and CDSP firmware.
  mesonFlags = [
    "-Dgpu_copy=enabled"
    "-Dcdsp_vpp=disabled"
    "-Dvulkan_vpp=enabled"
  ];

  doCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;

  meta = {
    description = "VA-API backend for Qualcomm Iris stateful V4L2 codecs";
    homepage = "https://github.com/radxa-pkg/qcom-va-driver";
    license = lib.licenses.mit;
    platforms = [ "aarch64-linux" ];
  };
}
