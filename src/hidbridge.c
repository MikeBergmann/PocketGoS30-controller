// Bridge: evdev "PocketGo S30 Gamepad" -> HID gamepad reports on /dev/hidg0.
// Report (5 bytes, matches rootfs/usr/libexec/hid-gadget):
//   [0..1] 16 button bits, little endian; [2] hat (0 = centred, 1 = N .. 8 = NW); [3] X; [4] Y
// Build: arm-linux-gnueabihf-gcc -O2 -static -o hidbridge hidbridge.c
#include <errno.h>
#include <fcntl.h>
#include <linux/input.h>
#include <poll.h>
#include <stdio.h>
#include <string.h>
#include <sys/ioctl.h>
#include <unistd.h>
#include "stickcal.h"

#define PAD_NAME "PocketGo S30 Gamepad"
#define HIDG "/dev/hidg0"

static const struct { int code; int bit; } buttons[] = {
	{ BTN_SOUTH, 0 }, { BTN_EAST, 1 }, { BTN_NORTH, 2 }, { BTN_WEST, 3 },
	{ BTN_TL, 4 }, { BTN_TR, 5 }, { BTN_TL2, 6 }, { BTN_TR2, 7 },
	{ BTN_SELECT, 8 }, { BTN_START, 9 }, { BTN_THUMBL, 10 },
	{ KEY_VOLUMEUP, 11 }, { KEY_VOLUMEDOWN, 12 },
};
#define NBUTTONS (sizeof(buttons) / sizeof(buttons[0]))

// Index = up | down << 1 | left << 2 | right << 3; impossible combinations give centred
static const unsigned char hat_table[16] = {
	0, 1, 5, 0,
	7, 8, 6, 0,
	3, 2, 4, 0,
	0, 0, 0, 0,
};

// The pad itself (by name), or the device that has the volume keys (gpio-keys)
static int open_dev(int volume)
{
	char path[64], name[128];
	for (int i = 0; i < 32; i++) {
		snprintf(path, sizeof(path), "/dev/input/event%d", i);
		int fd = open(path, O_RDONLY);
		if (fd < 0)
			continue;
		if (volume) {
			unsigned char keys[KEY_MAX / 8 + 1] = { 0 };
			ioctl(fd, EVIOCGBIT(EV_KEY, sizeof(keys)), keys);
			if (keys[KEY_VOLUMEUP / 8] & (1 << (KEY_VOLUMEUP % 8)))
				return fd;
		} else if (ioctl(fd, EVIOCGNAME(sizeof(name)), name) > 0 && !strcmp(name, PAD_NAME)) {
			return fd;
		}
		close(fd);
	}
	return -1;
}

static int keystate(int fd, int code)
{
	unsigned char keys[KEY_MAX / 8 + 1] = { 0 };
	ioctl(fd, EVIOCGKEY(sizeof(keys)), keys);
	return !!(keys[code / 8] & (1 << (code % 8)));
}

static unsigned char absvalue(int fd, int axis)
{
	struct input_absinfo ai;
	if (ioctl(fd, EVIOCGABS(axis), &ai) < 0)
		return axis == ABS_X ? stickcal_default.cx : stickcal_default.cy;
	return ai.value;
}

static struct stickcal cal;

// x, y are the raw stick values; they are calibrated here
static void send_report(int hid, int bits, int dpad, unsigned char x, unsigned char y)
{
	unsigned char r[5] = { bits & 0xff, bits >> 8, hat_table[dpad],
			       stick_scale(x, cal.cx, cal.xmin, cal.xmax), stick_scale(y, cal.cy, cal.ymin, cal.ymax) };
	// Not enumerated / host asleep: the write fails, drop the report
	if (write(hid, r, sizeof(r)) < 0 && errno != EAGAIN && errno != ESHUTDOWN && errno != EINTR)
		perror("write " HIDG);
}

int main(void)
{
	int pad, hid;

	stickcal_load(&cal, STICKCAL_FILE);
	while ((pad = open_dev(0)) < 0) {
		fprintf(stderr, "waiting for %s\n", PAD_NAME);
		sleep(1);
	}
	while ((hid = open(HIDG, O_WRONLY | O_NONBLOCK)) < 0) {
		fprintf(stderr, "waiting for " HIDG ": %s\n", strerror(errno));
		sleep(1);
	}

	int vol = open_dev(1);	// optional
	int bits = 0;
	unsigned char x = absvalue(pad, ABS_X), y = absvalue(pad, ABS_Y);
	for (unsigned i = 0; i < NBUTTONS; i++)
		if (keystate(buttons[i].code >= KEY_VOLUMEDOWN && buttons[i].code <= KEY_VOLUMEUP ? vol : pad, buttons[i].code))
			bits |= 1 << buttons[i].bit;
	int dpad = keystate(pad, BTN_DPAD_UP) | keystate(pad, BTN_DPAD_DOWN) << 1 |
		   keystate(pad, BTN_DPAD_LEFT) << 2 | keystate(pad, BTN_DPAD_RIGHT) << 3;
	send_report(hid, bits, dpad, x, y);

	struct pollfd pfd[2] = { { pad, POLLIN, 0 }, { vol, POLLIN, 0 } };
	struct input_event ev;
	while (poll(pfd, vol >= 0 ? 2 : 1, -1) >= 0) {
		int src = (pfd[0].revents & POLLIN) ? 0 : (pfd[1].revents & POLLIN) ? 1 : -1;
		if (src < 0 || read(pfd[src].fd, &ev, sizeof(ev)) != sizeof(ev))
			break;
		if (ev.type == EV_KEY) {
			int dbit = ev.code == BTN_DPAD_UP ? 1 : ev.code == BTN_DPAD_DOWN ? 2 :
				   ev.code == BTN_DPAD_LEFT ? 4 : ev.code == BTN_DPAD_RIGHT ? 8 : 0;
			if (dbit)
				dpad = ev.value ? dpad | dbit : dpad & ~dbit;
			for (unsigned i = 0; i < NBUTTONS; i++)
				if (buttons[i].code == ev.code)
					bits = ev.value ? bits | 1 << buttons[i].bit : bits & ~(1 << buttons[i].bit);
		} else if (ev.type == EV_ABS) {
			if (ev.code == ABS_X)
				x = ev.value;
			else if (ev.code == ABS_Y)
				y = ev.value;
		} else if (ev.type == EV_SYN && ev.code == SYN_REPORT) {
			send_report(hid, bits, dpad, x, y);
		}
	}
	return 1;
}
