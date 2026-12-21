#!/bin/sh
# Turn a silent whole-device hang into a pstore-recorded panic on BananaOS 0.8.1.
# Runtime sysctls only: does NOT touch any port file, Lua, payload or recipe.
# Effects are lost on reboot, so re-run this after every power cycle.
set -u

SYS=/proc/sys/kernel
RUMBLE=/sys/devices/platform/rocknix-singleadc-joypad/rumble_enable

echo "=== before ==="
for f in sysrq hung_task_panic hung_task_timeout_secs panic; do
    printf '%s=%s\n' "$f" "$(cat "$SYS/$f" 2>/dev/null || echo NA)"
done
printf 'rumble_enable=%s\n' "$(cat "$RUMBLE" 2>/dev/null || echo NA)"
printf 'pstore_files='; find /sys/fs/pstore -type f 2>/dev/null | tr '\n' ' '; echo

set_sysctl() {
    f="$SYS/$1"; v="$2"
    if [ -w "$f" ]; then
        printf '%s' "$v" > "$f" 2>/dev/null || echo "[warn] cannot set $1"
    else
        echo "[warn] $1 not writable"
    fi
}

set_sysctl sysrq 1                     # allow Magic SysRq from serial console
set_sysctl hung_task_panic 1           # panic on a task stuck in D state
set_sysctl hung_task_timeout_secs 30   # detect within 30s instead of 120s
[ -w "$SYS/softlockup_panic" ] && set_sysctl softlockup_panic 1
set_sysctl panic 10                   # reboot 10s after panic; keeps ramoops intact

echo "=== after ==="
for f in sysrq hung_task_panic hung_task_timeout_secs panic softlockup_panic; do
    printf '%s=%s\n' "$f" "$(cat "$SYS/$f" 2>/dev/null || echo NA)"
done
echo "ramoops=$(dmesg | grep -o 'ramoops: using [^ ]*' | head -1)"
echo "console=$(grep -o 'console=[^ ]*' /proc/cmdline)"
echo "=== after reboot, read: /sys/fs/pstore/dmesg-ramoops-* ==="
