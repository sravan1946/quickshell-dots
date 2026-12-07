#!/usr/bin/env python3
# Top processes for the sys panel (5 by cpu, 8 by memory for the memory map), plus the readings only the panel shows (GPU, clock, pressure).
# Prints one JSON line every `interval` s until killed; SysMon runs it only while the panel is
# open or cpu/ram is pegged. Processes are grouped by name (all of brave's renderers are "brave"),
# cpu is % of the whole machine (same scale as the bar), memory is summed RSS (shared pages
# count twice: shortcut: RSS overcounts multi-process apps, switch to smaps_rollup PSS if it misleads).
import glob, json, os, sys, time

interval = float(sys.argv[1]) if len(sys.argv) > 1 else 2.0
hz = os.sysconf("SC_CLK_TCK")
ncpu = os.cpu_count() or 1
page = os.sysconf("SC_PAGE_SIZE") // 1024
me = os.getpid()
gpu = next(iter(glob.glob("/sys/class/drm/card*/device/gpu_busy_percent")), "")
gdir = os.path.dirname(gpu)
freqs = glob.glob("/sys/devices/system/cpu/cpu[0-9]*/cpufreq/scaling_cur_freq")


def read(p):
    try:
        with open(p) as f:
            return f.read()
    except OSError:
        return ""


def sample():
    out = {}
    for pid in os.listdir("/proc"):
        if not pid.isdigit() or int(pid) == me:
            continue
        s = read(f"/proc/{pid}/stat")
        if not s:
            continue
        # comm sits in parens and may itself hold spaces or parens
        l, r = s.find("("), s.rfind(")")
        f = s[r + 2:].split()
        if len(f) < 22:
            continue
        rss = int(f[21]) * page   # field 24 overall: resident pages
        if f[0] == "Z" or (rss == 0 and int(f[13]) + int(f[14]) == 0):
            continue              # zombies and idle kernel threads
        out[int(pid)] = (s[l + 1:r], int(f[11]) + int(f[12]), rss)
    return out


def psi(kind):
    t = read(f"/proc/pressure/{kind}")
    try:
        return float(t.split("avg10=")[1].split()[0])
    except IndexError:
        return 0.0


prev, pt = sample(), time.monotonic()
wait = 0.25   # the first reading comes quickly, so the panel isn't empty for a whole interval
while True:
    time.sleep(wait)
    wait = interval
    cur, ct = sample(), time.monotonic()
    span = (ct - pt) * hz * ncpu
    groups = {}
    for pid, (name, ticks, rss) in cur.items():
        g = groups.setdefault(name, [name, 0.0, 0, []])
        old = prev.get(pid)
        if old and old[0] == name:
            g[1] += 100 * max(0, ticks - old[1]) / span
        g[2] += rss
        g[3].append(pid)
    prev, pt = cur, ct
    rows = list(groups.values())
    top = lambda k, n=5: [[g[0], round(g[1], 1), g[2], g[3]] for g in sorted(rows, key=k, reverse=True)[:n]]
    mhz = [int(read(f) or 0) for f in freqs]
    msg = {
        "cpu": top(lambda g: g[1]),
        "mem": top(lambda g: g[2], 8),
        "psi": [psi("cpu"), psi("memory"), psi("io")],
        "mhz": round(sum(mhz) / len(mhz) / 1000) if mhz else 0,
        "gpu": int(read(gpu) or -1) if gpu else -1,
        "vram": [int(read(f"{gdir}/mem_info_vram_used") or 0) // 1024, int(read(f"{gdir}/mem_info_vram_total") or 0) // 1024] if gdir else [0, 0],
    }
    print(json.dumps(msg, separators=(",", ":")), flush=True)
