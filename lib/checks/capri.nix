{ capri, lib }:
let
  kernel = capri.boot.kernelPackages.kernel;
  service = capri.systemd.services.capri-screen-button;
  firmwareService = capri.systemd.services.capri-firmware;
  initrdFirmwareService = capri.boot.initrd.systemd.services.capri-firmware;
in
assert kernel.version == "7.4";
assert kernel.modDirVersion == "7.4.0";
assert kernel.src.url == "https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-7.4.tar.xz";
assert builtins.any (patch: patch.name == "capri-hardware") kernel.kernelPatches;
assert capri.hardware.deviceTree.name == "qcom/sm4250-motorola-capri-power.dtb";
assert builtins.elem "firmware_class.path=/run/capri-firmware" capri.boot.kernelParams;
assert builtins.elem "dm_mod" capri.boot.initrd.availableKernelModules;
assert builtins.elem "ath10k/WCN3990/hw1.0/firmware-5.bin" capri.boot.initrd.extraFirmwarePaths;
assert builtins.elem "qca/cmbtfw12.tlv" capri.boot.initrd.extraFirmwarePaths;
assert builtins.elem "qca/cmnv12.bin" capri.boot.initrd.extraFirmwarePaths;
assert builtins.elem "initrd.target" initrdFirmwareService.wantedBy;
assert builtins.elem "multi-user.target" firmwareService.wantedBy;
assert kernel.structuredExtraConfig.QCOM_PD_MAPPER == lib.kernel.yes;
assert kernel.structuredExtraConfig.WATCHDOG_HANDLE_BOOT_ENABLED == lib.kernel.yes;
assert !(capri.systemd.services ? capri-qrtr-ns);
assert !(capri.systemd.services ? capri-pd-mapper);
assert !(capri.systemd.services ? capri-wifi-driver);
assert builtins.elem "capri-firmware.service" capri.systemd.services.capri-tqftpserv.requires;
assert builtins.elem "capri-rmtfs.service" capri.systemd.services.capri-modem-start.requires;
assert builtins.elem "capri-tqftpserv.service" capri.systemd.services.capri-modem-start.requires;
assert
  capri.environment.etc."wifi/WCNSS_qcom_cfg.ini".source
  == "/run/capri-stock/vendor/etc/wifi/WCNSS_qcom_cfg.ini";
assert !(builtins.elem "novatek-nt36525b-capri" capri.boot.kernelModules);
assert builtins.elem "multi-user.target" service.wantedBy;
assert builtins.elem "buffyboard.service" service.after;
assert lib.hasSuffix "/bin/capri-screen-button watch" service.serviceConfig.ExecStart;
assert lib.hasSuffix "/bin/capri-screen-button on" service.serviceConfig.ExecStopPost;
assert service.serviceConfig.Restart == "on-failure";
true
