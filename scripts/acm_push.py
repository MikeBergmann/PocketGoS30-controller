#!/usr/bin/env python3
"""Upload a file to the S30 through its USB ACM shell (gzip + base64), verify md5.
Survives USB re-enumeration (the link drops every few seconds to minutes on some hosts): the file is sent in small
verified chunks and resumed from the size of the remote file after a reconnect.
Usage: scripts/acm_push.py [-d /dev/ttyACM0] local_file /remote/path
Needs access to the serial port (the agent sandbox has to be unsandboxed)."""
import base64, glob, gzip, hashlib, os, sys, termios, time

CHUNK = 77 * 40     # whole base64 lines; ~3 KB fits the tty line buffer comfortably
dev = None     # default: the newest /dev/ttyACM* (the number changes after every re-enumeration)
args = sys.argv[1:]
if args[:1] == ["-d"]:
    dev, args = args[1], args[2:]
local, remote = args
fd = -1


def connect():
    global fd
    if fd >= 0:
        try:
            os.close(fd)
        except OSError:
            pass
    for _ in range(120):
        try:
            fd = os.open(dev or sorted(glob.glob("/dev/ttyACM*"), key=os.path.getmtime)[-1], os.O_RDWR | os.O_NOCTTY)
            break
        except (OSError, IndexError):
            time.sleep(0.5)
    else:
        sys.exit("cannot open the ACM port")
    attrs = termios.tcgetattr(fd)
    attrs[0] = attrs[1] = attrs[3] = 0
    attrs[2] = termios.CS8 | termios.CREAD | termios.CLOCAL
    attrs[4] = attrs[5] = termios.B115200
    attrs[6][termios.VMIN], attrs[6][termios.VTIME] = 0, 1
    termios.tcsetattr(fd, termios.TCSANOW, attrs)
    time.sleep(1.0)     # the shell on the pad restarts after a hangup
    drain()


def drain(seconds=0.3):
    buf, end = b"", time.time() + seconds
    while time.time() < end:
        buf += os.read(fd, 4096)
    return buf.decode(errors="replace").replace("\r", "")


def run(cmd, wait=10):
    """Run one command line; return its output (between our markers)."""
    os.write(fd, ("\necho S30ST''ART; %s\necho S30E''ND\n" % cmd).encode())
    buf, end = "", time.time() + wait
    while time.time() < end and "S30END" not in buf.split("S30START", 1)[-1]:
        buf += drain(0.2)
    if "S30START" not in buf or "S30END" not in buf:
        raise OSError("no answer")
    return buf.split("S30START", 1)[1].split("S30END", 1)[0]


def remote_size():
    out = run("[ -f /tmp/push.b64 ] && wc -c < /tmp/push.b64 || echo 0")
    return int(out.split()[0])


def send_chunk(data):
    os.write(fd, b"\nstty -echo; cat > /tmp/chunk; stty echo\n")
    time.sleep(0.2)
    drain(0.1)
    for i in range(0, len(data), 77 * 10):
        os.write(fd, data[i:i + 77 * 10])
        time.sleep(0.06)
    time.sleep(0.2)
    os.write(fd, b"\x04")
    time.sleep(0.3)
    drain(0.1)
    if int(run("wc -c < /tmp/chunk").split()[0]) != len(data):
        raise OSError("chunk length mismatch")
    run("cat /tmp/chunk >> /tmp/push.b64")


data = open(local, "rb").read()
want = hashlib.md5(data).hexdigest()
b64 = base64.encodebytes(gzip.compress(data, 9))
connect()
try:
    run("rm -f /tmp/push.b64 /tmp/chunk")
except OSError:
    pass

pos, drops = -1, 0
while pos != len(b64):
    try:
        pos = remote_size()
        if pos >= len(b64):
            break
        send_chunk(b64[pos:pos + CHUNK])
        print("\r%d/%d bytes" % (min(pos + CHUNK, len(b64)), len(b64)), end="", file=sys.stderr)
    except (OSError, ValueError, IndexError):
        drops += 1
        print("\n" + repr(sys.exc_info()[1]), file=sys.stderr)
        if drops > 60:
            sys.exit("too many reconnects")
        print("\nlink dropped (%d), reconnecting" % drops, file=sys.stderr)
        connect()
        pos = -1
print(file=sys.stderr)

for _ in range(10):
    try:
        out = run("base64 -d /tmp/push.b64 | gunzip > /tmp/push.bin; md5sum /tmp/push.bin", 20)
        break
    except OSError:
        connect()
if want not in out:
    sys.exit("md5 mismatch, expected %s, got: %s" % (want, out[-200:]))
print(run("chmod 755 /tmp/push.bin; mv /tmp/push.bin %s; rm -f /tmp/push.b64 /tmp/chunk; echo installed" % remote).strip())
