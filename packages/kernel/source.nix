# Both phones use the same unmodified upstream Linux revision.
{ fetchurl }:
{
  version = "7.4-rc6";
  modDirVersion = "7.4.0-rc6";
  src = fetchurl {
    name = "linux-7.4-rc6.tar.gz";
    url = "https://codeload.github.com/torvalds/linux/tar.gz/292ac9b693fa0ccb541abb54c60a8507507ce364";
    hash = "sha256-Sy4JH82tA/nazXVXiqTZuoSMDTHP9OjB6AXsqTmECL0=";
  };
}
