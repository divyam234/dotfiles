{ pkgs, ... }:
let
  # Resolve IRQs by registered action, not boot-specific IRQ numbers.
  irqAffinity = pkgs.writeShellScript "lemonades-irq-affinity" ''
    set -eu

    assign() {
      name="$1"
      cpu="$2"
      irq=$(${pkgs.gawk}/bin/awk -v name="$name" '
        $NF == name && $1 ~ /^[0-9]+:$/ {
          sub(/:$/, "", $1)
          print $1
        }
      ' /proc/interrupts)
      case "$irq" in
        ""|*[!0-9]*)
          echo "$name: no unique IRQ found, leaving affinity unchanged" >&2
          return 0
          ;;
      esac
      path="/proc/irq/$irq"
      if ! printf '%s\n' "$cpu" > "$path/smp_affinity_list"; then
        echo "$name: unable to set IRQ $irq affinity" >&2
        return 0
      fi
      effective=$(${pkgs.coreutils}/bin/cat "$path/effective_affinity_list")
      echo "$name IRQ $irq: requested CPU $cpu, effective CPU $effective"
      if [ "$effective" != "$cpu" ]; then
        echo "$name: requested affinity not effective" >&2
      fi
    }

    # Leave display IRQs at their defaults; distribute GPU, storage and video
    # IRQs over distinct little cores to reduce interrupt starvation.
    assign gpu-irq 1
    assign gmu 1
    assign ufshcd 2
    assign iris 3
  '';

  # Use MSM devcoredump instead of keeping hangrd open: a slow hangrd reader
  # can block the GPU recovery worker.
  gpuDump = pkgs.writeShellScript "lemonades-gpu-dump" ''
    set -eu
    umask 077
    case "$1" in
      devcd[0-9]*) ;;
      *) exit 1 ;;
    esac

    dump="/sys/class/devcoredump/$1"
    device=$(${pkgs.coreutils}/bin/readlink -f "$dump/failing_device") || exit 0
    case "$device" in
      */3d00000.gpu) ;;
      *) exit 0 ;;
    esac
    [ -r "$dump/data" ] || exit 0

    dir=/var/log/lemonades-gpu
    tmp=$(${pkgs.coreutils}/bin/mktemp "$dir/.capture.XXXXXX")
    trap '${pkgs.coreutils}/bin/rm -f "$tmp"' EXIT

    # Retain two dumps of at most 16 MiB each. Do not enable rd_full or
    # acknowledge/free the kernel dump from the collector.
    status=0
    ${pkgs.coreutils}/bin/timeout --kill-after=2s 15s \
      ${pkgs.coreutils}/bin/head -c 16777216 "$dump/data" > "$tmp" || status=$?
    if [ -s "$tmp" ]; then
      if [ -f "$dir/latest.dump" ]; then
        ${pkgs.coreutils}/bin/mv -f "$dir/latest.dump" "$dir/previous.dump"
      fi
      ${pkgs.coreutils}/bin/mv -f "$tmp" "$dir/latest.dump"
      echo "Saved GPU dump (read status $status)"
    fi
    exit "$status"
  '';
in
{
  systemd.services.lemonades-irq-affinity = {
    description = "Separate Lemonades GPU, UFS and video interrupts";
    wantedBy = [ "multi-user.target" ];
    after = [ "systemd-udev-trigger.service" ];
    serviceConfig = {
      Type = "oneshot";
      ExecStart = irqAffinity;
      TimeoutStartSec = 15;
    };
  };

  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="devcoredump", KERNEL=="devcd*", TAG+="systemd", ENV{SYSTEMD_WANTS}+="lemonades-gpu-dump@%k.service"
  '';

  systemd.services."lemonades-gpu-dump@" = {
    description = "Capture Lemonades GPU device coredump %i";
    serviceConfig = {
      Type = "oneshot";
      ExecStart = "${gpuDump} %i";
      LogsDirectory = "lemonades-gpu";
      LogsDirectoryMode = "0700";
      UMask = "0077";
      TimeoutStartSec = 20;
      TimeoutStopSec = 3;
    };
  };

  systemd.tmpfiles.rules = [
    "d /var/log/lemonades-gpu 0700 root root 7d"
  ];
}
