{
  lib,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
  makeWrapper,
  patchelf,
  zstd,
  coreutils,
  systemd,
  xwayland,
  xkeyboard_config,
  libgbm,
  seatd,
  libinput,
  libxkbcommon,
  stdenv,
  fontconfig,
  polkit,
  glib,
  libglvnd,
  libpulseaudio,
  pam,
  vulkan-loader,
  wayland,
}:
let
  version = "0.7.3";
  # Both hashes were taken from archives authenticated with Denial's release key
  # AE4108FA5E91E26BE0EE331E0F5B3AD16E023091. Update the shell and engine together.
  release = "https://packages.denialwm.org/arch/aarch64";
  shell = fetchurl {
    url = "${release}/denial-${version}-1-aarch64.pkg.tar.zst";
    hash = "sha256-s3zo59hWaz5pADfZnncV1ftqk0fa71Mxzq9sV+uBu7E=";
  };
  engine = fetchurl {
    url = "${release}/denial-flutter-engine-1:${version}-1-aarch64.pkg.tar.zst";
    hash = "sha256-2Y1Wd3U2X3ui/5EA1hkGaLhk8XQyM9TRrbYzuwQqswI=";
  };
in
stdenvNoCC.mkDerivation {
  pname = "denial";
  inherit version;
  dontUnpack = true;
  dontStrip = true;

  nativeBuildInputs = [
    autoPatchelfHook
    makeWrapper
    patchelf
    zstd
  ];
  buildInputs = [
    libgbm
    seatd
    systemd
    libinput
    libxkbcommon
    stdenv.cc.cc.lib
    fontconfig
    polkit
    glib
  ];

  installPhase = ''
    runHook preInstall

    mkdir -p "$out"
    tar -xf ${shell} -C "$out" --strip-components=1 usr
    tar -xf ${engine} -C "$out" --strip-components=1 usr
    # The beta session does not install Arch's privileged OOM or fingerprint helpers.
    rm -r "$out/lib/systemd/system" "$out/lib/systemd/system-sleep" \
      "$out/lib/elogind" "$out/share/polkit-1"
    rm "$out/lib/denial/denial-protect-session"

    # Noctalia sorts by display name, independent of the default session.
    substituteInPlace "$out/share/wayland-sessions/denial.desktop" \
      --replace-fail 'Name=Denial' 'Name=Try Denial' \
      --replace-fail /usr/bin/denial-session "$out/bin/denial-session"
    substituteInPlace "$out/lib/systemd/user/denial-polkit-agent.service" \
      --replace-fail /usr/bin/denial-polkit-agent "$out/bin/denial-polkit-agent"
    substituteInPlace "$out/lib/systemd/user/denial-portal.service" \
      "$out/share/dbus-1/services/org.freedesktop.impl.portal.desktop.denial.service" \
      --replace-fail /usr/bin/denial-portal "$out/bin/denial-portal"
    substituteInPlace "$out/share/applications/"*.desktop \
      --replace-fail /usr/lib/denial-apps/settings "$out/bin/denial-settings"

    patchShebangs "$out/bin/denial-session"
    wrapProgram "$out/bin/denial-session" \
      --prefix PATH : ${
        lib.makeBinPath [
          coreutils
          systemd
          xwayland
        ]
      } \
      --set-default XKB_CONFIG_ROOT ${xkeyboard_config}/share/X11/xkb
    wrapProgram "$out/bin/denial-portal" \
      --add-flags "--dialog $out/lib/denial-apps/polkit"

    runHook postInstall
  '';

  # Denial and Settings load these at runtime rather than declaring ELF dependencies.
  # Append after autoPatchelf has resolved the ordinary ELF dependencies.
  postPhases = [ "runtimeLibraryPhase" ];
  runtimeLibraryPhase = ''
    patchelf --add-rpath ${
      lib.makeLibraryPath [
        libglvnd
        libpulseaudio
        pam
        vulkan-loader
      ]
    } "$out/bin/deniald"
    for app in settings polkit; do
      patchelf --add-rpath ${
        lib.makeLibraryPath [
          libglvnd
          vulkan-loader
          wayland
        ]
      } "$out/lib/denial-apps/$app"
    done
  '';

  passthru.providedSessions = [ "denial" ];
  meta = {
    description = "Flutter-native Wayland compositor and mobile shell";
    homepage = "https://github.com/denialwm/denial";
    license = lib.licenses.gpl3Plus;
    platforms = [ "aarch64-linux" ];
  };
}
