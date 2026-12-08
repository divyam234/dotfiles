{ capri, lib }:
let
  kernel = capri.boot.kernelPackages.kernel;
  service = capri.systemd.services.capri-screen-button;
in
assert kernel.version == "7.4-rc5";
assert kernel.modDirVersion == "7.4.0-rc5";
assert
  kernel.src.url
  == "https://github.com/torvalds/linux/archive/fe6ff8d5d675c01793b9f051d16055dd4aa75244.tar.gz";
assert builtins.any (patch: patch.name == "capri-hardware") kernel.kernelPatches;
assert capri.hardware.deviceTree.name == "qcom/sm4250-motorola-capri-power.dtb";
assert builtins.elem "novatek/capri-djn-nt36525b.bin" capri.boot.initrd.extraFirmwarePaths;
assert !(builtins.elem "novatek-nt36525b-capri" capri.boot.kernelModules);
assert builtins.elem "multi-user.target" service.wantedBy;
assert builtins.elem "buffyboard.service" service.after;
assert lib.hasSuffix "/bin/capri-screen-button watch" service.serviceConfig.ExecStart;
assert lib.hasSuffix "/bin/capri-screen-button on" service.serviceConfig.ExecStopPost;
assert service.serviceConfig.Restart == "on-failure";
true
