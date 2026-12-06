#!/usr/bin/env python3
"""Run one shell command on the S30 through its USB ACM shell and print the output.
Usage: scripts/acm_run.py [-d /dev/ttyACM0] 'command'
Needs access to the serial port (the agent sandbox has to be unsandboxed)."""
import glob, os, sys, termios, time

dev = None     # default: the newest /dev/ttyACM*
args = sys.argv[1:]
if args[:1] == ["-d"]:
    dev, args = args[1], args[2:]
cmd = " ".join(args)

fd = os.open(dev or sorted(glob.glob("/dev/ttyACM*"), key=os.path.getmtime)[-1], os.O_RDWR | os.O_NOCTTY)
attrs = termios.tcgetattr(fd)
attrs[0] = attrs[1] = attrs[3] = 0          # raw: no input/output processing, no echo
attrs[2] = termios.CS8 | termios.CREAD | termios.CLOCAL
attrs[4] = attrs[5] = termios.B115200
attrs[6][termios.VMIN], attrs[6][termios.VTIME] = 0, 1
termios.tcsetattr(fd, termios.TCSANOW, attrs)

# Markers are assembled by the shell, so the echoed command line never matches them
os.write(fd, b"\n" + ("echo S30ST''ART; %s\necho S30E''ND\n" % cmd).encode())
buf, end = b"", time.time() + 20
while time.time() < end and b"S30END" not in buf:
    buf += os.read(fd, 4096)
text = buf.decode(errors="replace").replace("\r", "")
if "S30START" in text and "S30END" in text:
    print(text.split("S30START", 1)[1].split("S30END", 1)[0].strip("\n"))
else:
    print(text)
    sys.exit("no complete answer (timeout?)")
