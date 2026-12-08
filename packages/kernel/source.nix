# Both phones use the same unmodified upstream Linux revision.
{ fetchurl }:
{
  version = "7.4-rc5";
  modDirVersion = "7.4.0-rc5";
  src = fetchurl {
    url = "https://github.com/torvalds/linux/archive/fe6ff8d5d675c01793b9f051d16055dd4aa75244.tar.gz";
    hash = "sha256-uFK8xQvqdmqVbU7t8IHaBadllrYfi6Rz0Ynp2vhZ1t8=";
  };
}
