{ pkgs, ... }:
let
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
  traceSetup = pkgs.writeShellScript "lemonades-trace-setup" ''
    set -eu
    cd /sys/kernel/tracing/instances
    setup() {
      name=$1
      shift
      ${pkgs.coreutils}/bin/mkdir -p "$name"
      echo 0 > "$name/tracing_on"
      echo 256 > "$name/buffer_size_kb"
      for event in "$@"; do
        if [ -e "$name/events/$event/enable" ]; then
          echo 1 > "$name/events/$event/enable"
        else
          echo "Tracepoint unavailable: $event" >&2
        fi
      done
      echo 1 > "$name/tracing_on"
    }
    setup lemonades_diag power/cpu_frequency power/cpu_idle \
      rpmh/rpmh_send_msg rpmh/rpmh_tx_done drm_msm_gpu/msm_gpu_freq_change
    setup lemonades_graphics drm_msm_gpu/msm_gpu_submit \
      drm_msm_gpu/msm_gpu_submit_retired dpu/dpu_kms_wait_for_commit_done \
      dpu/dpu_crtc_complete_commit dma_fence/dma_fence_wait_start \
      dma_fence/dma_fence_wait_end dma_fence/dma_fence_signaled
  '';
in
{
  boot.kernel.sysctl = {
    # Preserve lockup diagnostics without forcing a panic or automatic reboot.
    "kernel.nmi_watchdog" = 0;
    "kernel.hardlockup_panic" = 0;
    "kernel.softlockup_panic" = 0;
    "kernel.panic_on_rcu_stall" = 0;
    "kernel.panic" = 0;
    "kernel.sysrq" = 24;
    "kernel.softlockup_all_cpu_backtrace" = 1;
    "kernel.hung_task_all_cpu_backtrace" = 1;
    "kernel.hung_task_timeout_secs" = 60;
    "kernel.hung_task_panic" = 0;
  };

  services.udev.extraRules = ''
    ACTION=="add", SUBSYSTEM=="devcoredump", KERNEL=="devcd*", TAG+="systemd", ENV{SYSTEMD_WANTS}+="lemonades-gpu-dump@%k.service"
  '';

  systemd = {
    services = {
      lemonades-trace-setup = {
        description = "Initialize bounded Lemonades diagnostic trace buffers";
        wantedBy = [ "multi-user.target" ];
        unitConfig.RequiresMountsFor = "/sys/kernel/tracing";
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          ExecStart = traceSetup;
          TimeoutStartSec = 15;
        };
      };

      "lemonades-gpu-dump@" = {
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

    };
    tmpfiles.rules = [
      "d /var/log/lemonades-gpu 0700 root root 7d"
    ];
  };
}
