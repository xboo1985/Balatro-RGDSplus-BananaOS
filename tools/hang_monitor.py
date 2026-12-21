#!/usr/bin/env python3
"""Device-side heartbeat recorder for whole-device hangs on BananaOS 0.8.1.

Why this exists: when the RG DS Plus hard-hangs, the kernel networking stack is
gone too (SSH / ping / ARP all fail), so any observer running on the host is
blind at the moment that matters. This script runs ON the device and appends a
one-line sample every second with O_SYNC + fsync, so the last samples survive a
forced power cycle on the exFAT /data card. After reboot, read the log to see
exactly where the freeze started: process state, wchan, utime, log growth,
rumble sysfs, and kernel sysctls.

Usage on the device:
    python3 /tmp/hang_monitor.py --seconds 600 --interval 1
    python3 /tmp/hang_monitor.py --seconds 600 --watchdog   # arm /dev/watchdog

WARNING about --watchdog: opening /dev/watchdog arms the hardware watchdog. If
this script stops (or the kernel stalls), the device reboots by itself. That is
useful for unattended evidence collection but changes reboot behaviour; do not
enable it unless intended. Close with a magic 'V' to disarm cleanly.
"""

import argparse
import os
import time


def read(path, default="NA"):
    try:
        with open(path, "rb") as f:
            return f.read().decode("utf-8", "replace").strip().replace("\t", " ")
    except (OSError, ValueError):
        return default


def read_first(path, default="NA"):
    parts = read(path).split()
    return parts[0] if parts else default


def procs():
    out = []
    try:
        names = os.listdir("/proc")
    except OSError:
        return "NA"
    for pid in names:
        if not pid.isdigit():
            continue
        cmd = read("/proc/%s/comm" % pid)
        if cmd not in ("love.aarch64", "run-port", "banana-ui", "launch.sh"):
            continue
        stat = read("/proc/%s/stat" % pid).split()
        # /proc/P/stat: field 3 = state, 14 = utime, 15 = stime
        state = stat[2] if len(stat) > 2 else "NA"
        utime = stat[13] if len(stat) > 14 else "NA"
        stime = stat[14] if len(stat) > 14 else "NA"
        wchan = read("/proc/%s/wchan" % pid, "NA")
        rss = "NA"
        for line in read("/proc/%s/status" % pid, "").splitlines():
            if line.startswith("VmRSS:"):
                rss = line.split(":", 1)[1].strip()
                break
        out.append("%s:%s:%s:%s/%s:%s:%s" % (pid, cmd, state, utime, stime, wchan, rss))
    return ",".join(out) if out else "none"


def sample(logdir):
    latest = os.path.join(logdir, "latest-path.txt")
    log = read(latest, "")
    lines, size, last = "NA", "NA", "NA"
    if log and os.path.isfile(log):
        try:
            size = str(os.path.getsize(log))
            with open(log, "rb") as f:
                data = f.read().splitlines()
            lines = str(len(data))
            last = data[-1].decode("utf-8", "replace")[:90].replace("\t", " ") if data else "empty"
        except OSError:
            pass
    return lines, size, last, os.path.basename(log) if log else "NA"


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--seconds", type=int, default=600)
    ap.add_argument("--interval", type=float, default=1.0)
    ap.add_argument("--out", default="/data/roms/ports/BalatroDual/logs/hang-monitor.log")
    ap.add_argument("--logdir", default="/data/roms/ports/BalatroDual/logs")
    ap.add_argument("--watchdog", action="store_true")
    args = ap.parse_args()

    wd = None
    if args.watchdog:
        try:
            wd = os.open("/dev/watchdog", os.O_WRONLY)
        except OSError as e:
            print("[monitor] watchdog open failed: %s" % e, flush=True)

    sync_flag = getattr(os, "O_SYNC", 0)  # Linux only; fsync below is the fallback
    fd = os.open(args.out, os.O_WRONLY | os.O_CREAT | os.O_APPEND | sync_flag, 0o666)
    header = ("# hang_monitor start=%s interval=%s seconds=%s watchdog=%s\n"
              % (time.strftime("%Y-%m-%d %H:%M:%S"), args.interval, args.seconds, bool(wd)))
    os.write(fd, header.encode())
    os.fsync(fd)
    print(header.strip(), flush=True)

    end = time.time() + args.seconds
    i = 0
    try:
        while time.time() < end:
            lines, size, last, name = sample(args.logdir)
            row = "\t".join([
                time.strftime("%H:%M:%S"),
                "i=%d" % i,
                "up=%s" % read_first("/proc/uptime"),
                "load=%s" % " ".join(read("/proc/loadavg").split()[:3]),
                "procs=%s" % procs(),
                "log=%s" % name,
                "lines=%s" % lines,
                "size=%s" % size,
                "last=%s" % last,
                "rumble=%s" % read("/sys/devices/platform/rocknix-singleadc-joypad/rumble_enable"),
                "sysrq=%s" % read("/proc/sys/kernel/sysrq"),
                "hung=%s" % read("/proc/sys/kernel/hung_task_panic"),
            ]) + "\n"
            os.write(fd, row.encode())
            os.fsync(fd)
            if wd is not None:
                os.write(wd, b"\0")
            i += 1
            time.sleep(args.interval)
    except KeyboardInterrupt:
        pass
    finally:
        tail = "# hang_monitor stop=%s samples=%d\n" % (time.strftime("%H:%M:%S"), i)
        os.write(fd, tail.encode())
        os.fsync(fd)
        os.close(fd)
        if wd is not None:
            try:
                os.write(wd, b"V")
            except OSError:
                pass
            os.close(wd)
        print(tail.strip(), flush=True)


if __name__ == "__main__":
    main()
