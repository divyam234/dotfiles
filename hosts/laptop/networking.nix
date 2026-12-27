{ lib, ... }:
{
  # This Ethernet-only laptop's Intel Wi-Fi firmware times out during probe.
  boot.kernelParams = [ "module_blacklist=iwlwifi" ];

  networking = {
    useDHCP = lib.mkDefault true;
  };
}
