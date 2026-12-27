{ lemonades }:
let
  kernel = lemonades.boot.kernelPackages.kernel;
  firmwareNames = map (package: package.name) lemonades.hardware.firmware.paths;
in
assert builtins.elem "lemonades-generic-firmware" firmwareNames;
assert builtins.elem "lemonades-gpu-firmware" firmwareNames;
assert !(builtins.any (name: builtins.match "linux-firmware.*" name != null) firmwareNames);
assert lemonades.hardware.firmwareCompression == "none";
assert lemonades.hardware.logitech.wireless.enable;
assert !lemonades.programs.solaar.enable;
assert kernel.version == "7.4.0";
assert kernel.modDirVersion == "7.4.0";
assert lemonades.hardware.deviceTree.name == "qcom/sm8250-oneplus-lemonades.dtb";
assert builtins.elem "panel-samsung-amb655x" lemonades.boot.initrd.kernelModules;
assert builtins.elem "msm" lemonades.boot.initrd.kernelModules;
assert lemonades.hardware.graphics.enable;
assert lemonades.fileSystems."/".device == "/dev/disk/by-label/NIXOS_LEMONADES";
assert lemonades.zramSwap.algorithm == "lz4";
assert !lemonades.systemd.services.buffyboard.enable;
true
