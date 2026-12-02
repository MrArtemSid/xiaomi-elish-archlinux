/* Probe ALSA PCM constraints: channels, formats, rates. */
#include <alsa/asoundlib.h>
#include <stdio.h>

int main(int argc, char **argv) {
	const char *dev = argc > 1 ? argv[1] : "hw:0,0";
	snd_pcm_t *pcm;
	int err = snd_pcm_open(&pcm, dev, SND_PCM_STREAM_PLAYBACK, SND_PCM_NONBLOCK);
	if (err < 0) { fprintf(stderr, "open: %s\n", snd_strerror(err)); return 1; }

	snd_pcm_hw_params_t *hw;
	snd_pcm_hw_params_alloca(&hw);
	snd_pcm_hw_params_any(pcm, hw);

	unsigned min = 0, max = 0;
	snd_pcm_hw_params_get_channels_min(hw, &min);
	snd_pcm_hw_params_get_channels_max(hw, &max);
	printf("channels: %u..%u\n", min, max);
	for (unsigned c = 1; c <= 8; c++) {
		unsigned ok4 = snd_pcm_hw_params_test_channels(pcm, hw, c);
		printf("  ch %u: %s\n", c, ok4 == 0 ? "ok" : snd_strerror(ok4));
	}
	for (int f = SND_PCM_FORMAT_S16_LE; f <= SND_PCM_FORMAT_S32_LE; f++)
		if (snd_pcm_hw_params_test_format(pcm, hw, (snd_pcm_format_t)f) == 0)
			printf("  fmt %s ok\n", snd_pcm_format_name((snd_pcm_format_t)f));

	snd_pcm_close(pcm);
	return 0;
}
