# Mainline Linux source pin for Capri.
{ fetchurl }:
{
  version = "7.4";
  modDirVersion = "7.4.0";
  src = fetchurl {
    name = "linux-7.4.tar.xz";
    url = "https://cdn.kernel.org/pub/linux/kernel/v7.x/linux-7.4.tar.xz";
    hash = "sha256-WeSkSScQEgwru7QwiiMBN9QOXDrd/aZW70QxU/AsXbY=";
  };
}
