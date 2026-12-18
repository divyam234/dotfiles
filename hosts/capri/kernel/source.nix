# Mainline Linux source pin for Capri.
{ fetchurl }:
{
  version = "7.4-rc6";
  modDirVersion = "7.4.0-rc6";
  src = fetchurl {
    name = "linux-7.4-rc6.tar.gz";
    url = "https://git.kernel.org/torvalds/t/linux-7.4-rc6.tar.gz";
    hash = "sha256-gpkhQPKtMJh3l+KbNaaOhNy9alHU5mgV67JpUkKeuCU=";
  };
}
