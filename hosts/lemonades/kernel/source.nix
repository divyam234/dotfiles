# divyam234/linux 7.4 fork with Nura SM8250 and Lemonades support.
{ fetchgit }:
{
  version = "7.4.0";
  modDirVersion = "7.4.0";
  src = fetchgit {
    name = "source";
    url = "https://github.com/divyam234/linux.git";
    rev = "91e8eff17e9604b04610cd678d19a03d391a6f5a";
    hash = "sha256-dffNTakOkYQtDgoWAgZtHOsXR9OQhuYraSChjKBanb0=";
    deepClone = false;
    fetchSubmodules = false;
  };
}
