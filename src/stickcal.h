// Analog stick calibration, shared by hidbridge and padmenu.
// File /etc/s30/stick.cal: one text line "cx cy xmin xmax ymin ymax" (raw 0..255 values from the pad's evdev).
#ifndef STICKCAL_H
#define STICKCAL_H
#include <stdio.h>
#include <stdlib.h>

#define STICKCAL_FILE "/etc/s30/stick.cal"
#define STICK_DEADZONE 6	// raw counts around the centre that report exactly centred

struct stickcal { int cx, cy, xmin, xmax, ymin, ymax; };

// Upstream's measured ranges (AGENTS.md): X 30-235, Y 47-218, centre ~0x8f/0x85
static const struct stickcal stickcal_default = { 143, 133, 30, 235, 47, 218 };

static int stickcal_axis_ok(int c, int min, int max)
{
	// Margin keeps the scale divisors positive (they are range minus deadzone)
	return min >= 0 && max <= 255 && c - min > 2 * STICK_DEADZONE && max - c > 2 * STICK_DEADZONE;
}

static int stickcal_valid(const struct stickcal *c)
{
	return stickcal_axis_ok(c->cx, c->xmin, c->xmax) && stickcal_axis_ok(c->cy, c->ymin, c->ymax);
}

// Defaults when the file is missing, unreadable or invalid
static void stickcal_load(struct stickcal *c, const char *path)
{
	struct stickcal t;
	FILE *f = fopen(path, "r");

	*c = stickcal_default;
	if (!f)
		return;
	if (fscanf(f, "%d %d %d %d %d %d", &t.cx, &t.cy, &t.xmin, &t.xmax, &t.ymin, &t.ymax) == 6 && stickcal_valid(&t))
		*c = t;
	fclose(f);
}

// Each side of the centre is scaled on its own: the centre maps to 128, min to 0 and max to 255.
// The deadzone is cut out first so the output stays continuous at its edge.
static unsigned char stick_scale(int v, int c, int min, int max)
{
	int d = v - c, out;

	if (abs(d) <= STICK_DEADZONE)
		return 128;
	if (d > 0)
		out = 128 + (d - STICK_DEADZONE) * 127 / (max - c - STICK_DEADZONE);
	else
		out = 128 - (-d - STICK_DEADZONE) * 128 / (c - min - STICK_DEADZONE);
	return out < 0 ? 0 : out > 255 ? 255 : out;
}
#endif
