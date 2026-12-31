# divyam234/linux 7.4 fork with Nura SM8250 and Lemonades support.
{ fetchgit }:
{
  version = "7.4.0";
  modDirVersion = "7.4.0";
  src = fetchgit {
    name = "source";
    url = "https://github.com/divyam234/linux.git";
    rev = "eec86fdd39809010836462205c971fe40e1fcef5";
    hash = "sha256-nglu+CdccO3FM6rtBtBA6PJKhd//v1Qs18qlpGpN9RE=";
    deepClone = false;
    fetchSubmodules = false;
  };
}
