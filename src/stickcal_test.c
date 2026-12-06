// Host check for stickcal.h: gcc -Wall -o /tmp/stickcal_test src/stickcal_test.c && /tmp/stickcal_test
#include <assert.h>
#include <string.h>
#include "stickcal.h"

int main(void)
{
	struct stickcal c = stickcal_default;

	// Centre, both ends, beyond the ends (noise / bad calibration) and inside the deadzone
	assert(stick_scale(c.cx, c.cx, c.xmin, c.xmax) == 128);
	assert(stick_scale(c.cx + STICK_DEADZONE, c.cx, c.xmin, c.xmax) == 128);
	assert(stick_scale(c.xmin, c.cx, c.xmin, c.xmax) == 0);
	assert(stick_scale(c.xmax, c.cx, c.xmin, c.xmax) == 255);
	assert(stick_scale(0, c.cx, c.xmin, c.xmax) == 0);
	assert(stick_scale(255, c.cx, c.xmin, c.xmax) == 255);
	assert(stick_scale(c.cy, c.cy, c.ymin, c.ymax) == 128);
	assert(stick_scale(c.ymax, c.cy, c.ymin, c.ymax) == 255);

	// Monotonic over the whole raw range
	for (int v = 1; v < 256; v++)
		assert(stick_scale(v, c.cx, c.xmin, c.xmax) >= stick_scale(v - 1, c.cx, c.xmin, c.xmax));

	// Validation: defaults are valid; a too-small sweep and out-of-range values are not
	assert(stickcal_valid(&c));
	c.xmax = c.cx + 10;
	assert(!stickcal_valid(&c));
	c = stickcal_default;
	c.ymax = 300;
	assert(!stickcal_valid(&c));

	// Loading: good file is used, bad or missing file gives defaults
	FILE *f = fopen("/tmp/stickcal_good", "w");
	fputs("128 128 20 240 30 230\n", f);
	fclose(f);
	stickcal_load(&c, "/tmp/stickcal_good");
	assert(c.cx == 128 && c.xmin == 20 && c.ymax == 230);
	f = fopen("/tmp/stickcal_bad", "w");
	fputs("128 128 120 130 30 230\n", f);
	fclose(f);
	stickcal_load(&c, "/tmp/stickcal_bad");
	assert(!memcmp(&c, &stickcal_default, sizeof(c)));
	stickcal_load(&c, "/tmp/stickcal_missing");
	assert(!memcmp(&c, &stickcal_default, sizeof(c)));

	puts("stickcal ok");
	return 0;
}
