#!/usr/bin/env python3
"""Show min/max/last of the pad's X/Y axes (HID report bytes 3 and 4) over N seconds.
Usage: scripts/hidwatch.py [seconds] [/dev/hidrawN]   (default 5 s, the hidraw node of the PocketGo S30 Gamepad)"""
import glob, os, select, sys, time

secs = float(sys.argv[1]) if len(sys.argv) > 1 else 5.0
dev = sys.argv[2] if len(sys.argv) > 2 else None
if not dev:
    for n in sorted(glob.glob("/sys/class/hidraw/hidraw*")):
        if "PocketGo" in open(n + "/device/uevent").read():
            dev = "/dev/" + os.path.basename(n)
fd = os.open(dev, os.O_RDONLY | os.O_NONBLOCK)
lo, hi, last, n = [255, 255], [0, 0], [None, None], 0
end = time.time() + secs
while time.time() < end:
    if select.select([fd], [], [], 0.1)[0]:
        r = os.read(fd, 16)
        if len(r) == 5:
            n += 1
            for i in (0, 1):
                last[i] = r[3 + i]
                lo[i], hi[i] = min(lo[i], r[3 + i]), max(hi[i], r[3 + i])
print("%s: %d reports; X min %s max %s last %s; Y min %s max %s last %s" % (dev, n, lo[0], hi[0], last[0], lo[1], hi[1], last[1]))
