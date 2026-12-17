_:
let
  stackSize = "2048";
in
{
  systemd.globalEnvironment.IETS_MAIN_STACK_MB = stackSize;
  environment.variables.IETS_MAIN_STACK_MB = stackSize;
}
