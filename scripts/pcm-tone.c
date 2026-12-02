/* Write a sine tone straight to an ALSA PCM, no PipeWire in the way.
 *   pcm-tone <device> <channels> [seconds] [rate]
 * e.g. pcm-tone hw:0,0 8 3 48000
 */
#include <alsa/asoundlib.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(int argc, char **argv) {
	const char *dev = argc > 1 ? argv[1] : "hw:0,0";
	unsigned ch = argc > 2 ? (unsigned)atoi(argv[2]) : 2;
	unsigned secs = argc > 3 ? (unsigned)atoi(argv[3]) : 3;
	unsigned rate = argc > 4 ? (unsigned)atoi(argv[4]) : 48000;
	const char *fmtname = argc > 5 ? argv[5] : "s32";
	int amp = argc > 6 ? atoi(argv[6]) : 0;
	snd_pcm_format_t fmt = SND_PCM_FORMAT_S32_LE;
	int32_t scale = 0x20000000;

	if (!strcmp(fmtname, "s16")) { fmt = SND_PCM_FORMAT_S16_LE; scale = amp ? amp : 0x2000; }
	else if (!strcmp(fmtname, "s24")) { fmt = SND_PCM_FORMAT_S24_LE; scale = 0x20000000; }
	else if (!strcmp(fmtname, "s32")) { fmt = SND_PCM_FORMAT_S32_LE; scale = amp ? amp : 0x20000000; }
	else { fprintf(stderr, "format must be s16/s24/s32\n"); return 1; }

	snd_pcm_t *pcm;
	int err = snd_pcm_open(&pcm, dev, SND_PCM_STREAM_PLAYBACK, 0);
	if (err < 0) { fprintf(stderr, "open: %s\n", snd_strerror(err)); return 1; }

	snd_pcm_hw_params_t *hw;
	snd_pcm_hw_params_alloca(&hw);
	snd_pcm_hw_params_any(pcm, hw);
	snd_pcm_hw_params_set_access(pcm, hw, SND_PCM_ACCESS_RW_INTERLEAVED);
	if ((err = snd_pcm_hw_params_set_format(pcm, hw, fmt)) < 0)
		fprintf(stderr, "format: %s\n", snd_strerror(err));
	err = snd_pcm_hw_params_set_channels(pcm, hw, ch);
	if (err < 0) { fprintf(stderr, "channels %u: %s\n", ch, snd_strerror(err)); return 1; }
	unsigned r = rate;
	err = snd_pcm_hw_params_set_rate_near(pcm, hw, &r, 0);
	if (err < 0) { fprintf(stderr, "rate: %s\n", snd_strerror(err)); return 1; }
	if ((err = snd_pcm_hw_params(pcm, hw)) < 0) { fprintf(stderr, "hw_params: %s\n", snd_strerror(err)); return 1; }
	printf("playing %u ch, %u Hz, %u s on %s\n", ch, r, secs, dev);

	snd_pcm_uframes_t frames = (snd_pcm_uframes_t)r * secs;
	size_t bytes_per_smp = (size_t)snd_pcm_format_width(fmt) / 8 * ch;
	unsigned char *buf = calloc(480, bytes_per_smp);
	for (snd_pcm_uframes_t i = 0; i < frames; i += 480) {
		for (unsigned f = 0; f < 480; f++) {
			double s = sin(2 * M_PI * 440.0 * (double)(i + f) / r);
			for (unsigned c = 0; c < ch; c++) {
				void *p = buf + f * bytes_per_smp + c * (bytes_per_smp / ch);
				if (fmt == SND_PCM_FORMAT_S16_LE)
					*(int16_t *)p = (int16_t)((double)scale * s);
				else
					*(int32_t *)p = (int32_t)((double)scale * s);
			}
		}
		snd_pcm_sframes_t w = snd_pcm_writei(pcm, buf, 480);
		if (w < 0) { fprintf(stderr, "write: %s\n", snd_strerror((int)w)); break; }
	}
	snd_pcm_drain(pcm);
	snd_pcm_close(pcm);
	free(buf);
	return 0;
}
