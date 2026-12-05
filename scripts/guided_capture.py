#!/usr/bin/env python3
"""Guided button capture for the S30 over adb (stock firmware).

For each button name, waits until a button GPIO changes, records the pin and the keycode, waits for release.
Order is fixed (see BUTTONS). Press and HOLD each button ~0.5 s when prompted, release, wait for the next prompt.
A button that is not pressed within TIMEOUT seconds is recorded as 'none'.
Output: dumps/btn_map.txt and a markdown table on stdout.
"""
import os, re, struct, subprocess, sys, time

ADB = r"D:\Entwicklung\Android\SDK\platform-tools\adb.exe"
BUTTONS = ["UP", "DOWN", "LEFT", "RIGHT", "A", "B", "X", "Y", "L", "R", "L2", "R2",
           "SELECT", "START", "MENU", "VOLUME UP", "VOLUME DOWN", "STICK CLICK (L3)"]
TIMEOUT = 40
EV = os.path.join("dumps", "ev_tmp.bin")


def sh(cmd):
    return subprocess.run([ADB, "shell", cmd], capture_output=True, text=True, errors="replace").stdout


def pins():
    d = {}
    for m in re.finditer(r"gpio-(\d+)\s+\(Zkswe POLLED Keys\s*\)\s+in\s+(hi|lo)", sh("cat /sys/kernel/debug/gpio")):
        d[int(m[1])] = m[2]
    return d


def pin_name(n):
    bank, idx = divmod(n, 32)
    return f"P{chr(ord('A') + bank)}{idx}"


def key_events():
    subprocess.run([ADB, "pull", "/tmp/ev.bin", EV], capture_output=True)
    data = open(EV, "rb").read()
    out = []
    for off in range(0, len(data) - 15, 16):
        _, _, typ, code, val = struct.unpack("<IIHHi", data[off:off + 16])
        if typ == 1 and val == 1:
            out.append(code)
    return out


def main():
    os.makedirs("dumps", exist_ok=True)
    sh("mount -t debugfs none /sys/kernel/debug 2>/dev/null")
    # kill any earlier recorder, start a fresh one (raw 32-bit struct input_event stream)
    for line in sh("ps").splitlines():
        if "cat /dev/input/event0" in line:
            sh(f"kill {line.split()[0]}")
    sh("rm -f /tmp/ev.bin; (cat /dev/input/event0 > /tmp/ev.bin &)")
    # freeze (never kill) the stock UI so presses do nothing
    es = ""
    for line in sh("ps").splitlines():
        if "emulationstation" in line:
            es = line.split()[0]
    if es:
        sh(f"kill -STOP {es}")
    result = {}
    try:
        idle = pins()
        if not idle:
            sys.exit("no GPIO table; is the device connected?")
        print(f"idle: {sum(v == 'hi' for v in idle.values())} high, {sum(v == 'lo' for v in idle.values())} low "
              f"(low at rest: {[pin_name(p) for p, v in idle.items() if v == 'lo']})", flush=True)
        used = set()
        seen_keys = 0
        for name in BUTTONS:
            print(f"\n>>> PRESS AND HOLD: {name}  (waiting {TIMEOUT}s)", flush=True)
            t0, got = time.time(), None
            while time.time() - t0 < TIMEOUT:
                cur = pins()
                diff = [p for p in cur if p in idle and cur[p] != idle[p] and p not in used]
                if diff:
                    got = diff
                    break
            if not got:
                print(f"    {name}: none (timeout)", flush=True)
                result[name] = (None, None)
                continue
            # wait for release so the next prompt starts clean
            time.sleep(0.15)
            t1 = time.time()
            while time.time() - t1 < 10:
                cur = pins()
                if all(cur.get(p) == idle[p] for p in idle):
                    break
            keys = key_events()
            new = keys[seen_keys:]
            seen_keys = len(keys)
            pin = got[0] if len(got) == 1 else got
            code = new[0] if new else None
            used.update(got)
            result[name] = (got, code)
            print(f"    {name}: {[pin_name(p) + '/gpio' + str(p) for p in got]}  "
                  f"keycode {('0x%02x' % code) if code is not None else '?'}", flush=True)
    finally:
        if es:
            sh(f"kill -CONT {es}")
        for line in sh("ps").splitlines():
            if "cat /dev/input/event0" in line:
                sh(f"kill {line.split()[0]}")

    lines = ["| button | gpio | pin | keycode | idle |", "|---|---|---|---|---|"]
    for name, (got, code) in result.items():
        if got is None:
            lines.append(f"| {name} | none | none | none | |")
        else:
            lines.append(f"| {name} | {', '.join(str(p) for p in got)} | {', '.join(pin_name(p) for p in got)} | "
                         f"{('0x%02x' % code) if code is not None else '?'} | {', '.join(idle[p] for p in got)} |")
    txt = "\n".join(lines)
    open(os.path.join("dumps", "btn_map.txt"), "w").write(txt + "\n")
    print("\n" + txt)
    unused = sorted(set(idle) - set(sum([g for g, _ in result.values() if g], [])))
    print("\nunassigned GPIOs:", [pin_name(p) + "/gpio" + str(p) for p in unused])


if __name__ == "__main__":
    main()
