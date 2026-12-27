{ lib, stdenv }:
stdenv.mkDerivation {
  pname = "capri-firmware-tools";
  version = "1.0";
  src = ./.;
  strictDeps = true;

  buildPhase = ''
    runHook preBuild
    $CC -std=c11 -O2 -Wall -Wextra -Werror firmware-tools.c -o capri-firmware-tools
    runHook postBuild
  '';

  doCheck = stdenv.buildPlatform.canExecute stdenv.hostPlatform;
  checkPhase = ''
    runHook preCheck
    $CC -std=c11 -O2 -Wall -Wextra -Werror test-firmware-tools.c -o test-firmware-tools
    ./test-firmware-tools
    runHook postCheck
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 capri-firmware-tools "$out/bin/capri-firmware-tools"
    runHook postInstall
  '';

  meta = {
    description = "Capri read-only super partition LpMetadata reader and ath10k board-2.bin packer";
    license = lib.licenses.gpl2Only;
    platforms = lib.platforms.linux;
    mainProgram = "capri-firmware-tools";
  };
}
