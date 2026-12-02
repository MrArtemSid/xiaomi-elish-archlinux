/* Dump ALSA controls whose name starts with a prefix.
 *   ctl-get hw:0 "TLH "        (all controls of one amp)
 *   ctl-get hw:0 "PCM Source"  (that control on every amp)
 */
#include <alsa/asoundlib.h>
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv)
{
	const char *dev = argc > 1 ? argv[1] : "hw:0";
	const char *prefix = argc > 2 ? argv[2] : "";
	snd_ctl_t *ctl = NULL;
	snd_ctl_elem_list_t *list = NULL;
	snd_ctl_elem_info_t *info = NULL;
	snd_ctl_elem_value_t *val = NULL;
	snd_ctl_elem_id_t *id = NULL;
	unsigned count;
	int err;

	if ((err = snd_ctl_open(&ctl, dev, 0)) < 0) {
		fprintf(stderr, "open: %s\n", snd_strerror(err));
		return 1;
	}
	snd_ctl_elem_list_malloc(&list);
	snd_ctl_elem_list(ctl, list);
	count = snd_ctl_elem_list_get_count(list);
	snd_ctl_elem_list_alloc_space(list, count);
	snd_ctl_elem_list(ctl, list);

	snd_ctl_elem_info_malloc(&info);
	snd_ctl_elem_value_malloc(&val);
	snd_ctl_elem_id_malloc(&id);

	for (unsigned n = 0; n < count; n++) {
		const char *name;
		snd_ctl_elem_type_t t;
		unsigned items;

		snd_ctl_elem_list_get_id(list, n, id);
		name = snd_ctl_elem_id_get_name(id);
		if (prefix[0] && strncmp(name, prefix, strlen(prefix)))
			continue;

		snd_ctl_elem_info_set_id(info, id);
		if (snd_ctl_elem_info(ctl, info) < 0)
			continue;
		snd_ctl_elem_value_set_id(val, id);
		if (snd_ctl_elem_read(ctl, val) < 0)
			continue;

		t = snd_ctl_elem_info_get_type(info);
		items = snd_ctl_elem_info_get_count(info);

		if (t == SND_CTL_ELEM_TYPE_ENUMERATED) {
			unsigned idx = snd_ctl_elem_value_get_enumerated(val, 0);
			const char *item = "?";
			snd_ctl_elem_info_set_item(info, idx);
			if (snd_ctl_elem_info(ctl, info) == 0)
				item = snd_ctl_elem_info_get_item_name(info);
			printf("%-32s %u:%s\n", name, idx, item ? item : "?");
		} else if (t == SND_CTL_ELEM_TYPE_INTEGER) {
			printf("%-32s", name);
			for (unsigned k = 0; k < items; k++)
				printf(" %ld", snd_ctl_elem_value_get_integer(val, k));
			printf("\n");
		} else if (t == SND_CTL_ELEM_TYPE_BOOLEAN) {
			printf("%-32s %s\n", name,
			       snd_ctl_elem_value_get_boolean(val, 0) ? "On" : "Off");
		}
	}

	snd_ctl_elem_id_free(id);
	snd_ctl_elem_value_free(val);
	snd_ctl_elem_info_free(info);
	snd_ctl_elem_list_free_space(list);
	snd_ctl_elem_list_free(list);
	snd_ctl_close(ctl);
	return 0;
}
