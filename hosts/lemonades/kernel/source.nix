# Official Nura SM8250 7.3.0 release; independent of Capri's kernel.
{ fetchzip }:
{
  version = "7.3.0";
  modDirVersion = "7.3.0";
  src = fetchzip {
    url = "https://gitlab.nura.eco/soc/qualcomm-sm8250/linux/-/archive/b483ab5235518cada49a23867023f47ded7aae94/linux-b483ab5235518cada49a23867023f47ded7aae94.tar.gz";
    hash = "sha256-OB+jovVwHV/8Qy839iSoHktMpJmOHmcBQ4z2vepXVRc=";
  };
}
