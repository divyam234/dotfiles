# Pin the official Nura SM8250 source independently of Capri's mainline kernel.
{ fetchgit }:
{
  version = "7.3.0";
  modDirVersion = "7.3.0";
  src = fetchgit {
    url = "https://gitlab.nura.eco/soc/qualcomm-sm8250/linux.git";
    rev = "7171827652f966bccba19ef2aa0f9ffde447ccab";
    hash = "sha256-JaHWYNWDKSvBQ0UJyqF65bSadF83KRBasXn7rql1DmY=";
    fetchSubmodules = false;
  };
}
