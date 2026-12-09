# Official Nura SM8250 release, independent of Capri's mainline kernel.
{ fetchzip }:
{
  version = "7.3.0";
  modDirVersion = "7.3.0";
  src = fetchzip {
    url = "https://gitlab.nura.eco/soc/qualcomm-sm8250/linux/-/archive/sm8250-7.3.0/linux-sm8250-7.3.0.tar.gz";
    hash = "sha256-JaHWYNWDKSvBQ0UJyqF65bSadF83KRBasXn7rql1DmY=";
  };
}
