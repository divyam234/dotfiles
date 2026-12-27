{
  lib,
  installShellFiles,
  makeWrapper,
  makeRustPlatform,
  podman,
  rust-bin,
  systemd,
}:

let
  rustToolchain = rust-bin.stable.latest.default;
  rustPlatform = makeRustPlatform {
    cargo = rustToolchain;
    rustc = rustToolchain;
  };
in
rustPlatform.buildRustPackage {
  pname = "svc";
  version = (lib.importTOML ./Cargo.toml).package.version;
  src = lib.cleanSourceWith {
    src = ./.;
    filter = path: _type: baseNameOf path != "target";
  };
  cargoLock.lockFile = ./Cargo.lock;
  doCheck = false;

  nativeBuildInputs = [
    installShellFiles
    makeWrapper
  ];
  postInstall = ''
    installShellCompletion --cmd svc \
      --bash <($out/bin/svc completions bash) \
      --fish <($out/bin/svc completions fish) \
      --zsh <($out/bin/svc completions zsh)
    $out/bin/svc man > svc.1
    installManPage svc.1

    wrapProgram $out/bin/svc \
      --prefix PATH : ${
        lib.makeBinPath [
          podman
          systemd
        ]
      }
  '';
}
