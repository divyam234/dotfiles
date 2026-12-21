# divyam234/linux 7.4 fork with Nura SM8250 and Lemonades support.
{ fetchgit }:
{
  version = "7.4.0";
  modDirVersion = "7.4.0";
  src = fetchgit {
    name = "source";
    url = "https://github.com/divyam234/linux.git";
    rev = "2524256956709defc6a8888a268c450ff77eb3dd";
    hash = "sha256-5i1+F74T0AGSFT9GT+vMfhHVvPYPA3cq9GzT1NJsOhg=";
    deepClone = false;
    fetchSubmodules = false;
  };
}
