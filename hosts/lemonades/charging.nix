{ pkgs, ... }:
let
  control = pkgs.writeShellApplication {
    name = "lemonades-charge";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      dir=/sys/class/power_supply/mp2650-charger
      test -d "$dir" || { echo "MP2650 charger unavailable" >&2; exit 1; }
      case "${"$"}{1:-status}" in
        status)
          for attr in charge_behaviour charge_control_start_threshold charge_control_end_threshold; do
            printf '%s: ' "$attr"
            cat "$dir/$attr"
          done
          ;;
        auto|inhibit-charge)
          printf '%s\n' "$1" > "$dir/charge_behaviour"
          ;;
        limit)
          start="${"$"}{2:-75}"
          end="${"$"}{3:-80}"
          [[ "$start" =~ ^[0-9]{1,3}$ && "$end" =~ ^[0-9]{1,3}$ ]] || exit 2
          (( 10#$start < 10#$end && 10#$end <= 100 )) || exit 2
          # Widen the upper bound first to avoid crossing the old threshold.
          echo 100 > "$dir/charge_control_end_threshold"
          printf '%s\n' "$start" > "$dir/charge_control_start_threshold"
          printf '%s\n' "$end" > "$dir/charge_control_end_threshold"
          echo auto > "$dir/charge_behaviour"
          ;;
        *) echo "Usage: lemonades-charge {status|auto|inhibit-charge|limit START END}" >&2; exit 2 ;;
      esac
    '';
  };
in
{
  # Report actual MP2650 bypass rather than tiny signed gauge currents.
  services.upower.package = pkgs.upower.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./upower-bypass-status.patch ];
  });
  environment.systemPackages = [ control ];
  systemd.services.lemonades-charge-limit = {
    description = "Restore MP2650 battery charging limits";
    wantedBy = [ "multi-user.target" ];
    unitConfig.ConditionPathExists = "/sys/class/power_supply/mp2650-charger/charge_behaviour";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${control}/bin/lemonades-charge limit 75 80";
      RemainAfterExit = true;
    };
  };
}
