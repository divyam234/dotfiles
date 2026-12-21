# divyam234/linux 7.4 fork with Nura SM8250 and Lemonades support.
{ fetchFromGitHub }:
{
  version = "7.4.0";
  modDirVersion = "7.4.0";
  src = fetchFromGitHub {
    owner = "divyam234";
    repo = "linux";
    rev = "2524256956709defc6a8888a268c450ff77eb3dd";
    hash = "sha256-5i1+F74T0AGSFT9GT+vMfhHVvPYPA3cq9GzT1NJsOhg=";
  };
}
