/* Set an ALSA control by name.
 *   ctl-set <card> <name> <value>
 * value: enumerated item name or #index, integer (optionally a,b,c), boolean 0/1
 */
#include <alsa/asoundlib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int main(int argc, char **argv) {
	if (argc < 4) {
		fprintf(stderr, "usage: %s <card> <name> <value|#index|--list>\n", argv[0]);
		return 2;
	}
	snd_hctl_t *hctl;
	snd_hctl_elem_t *elem = NULL;
	snd_ctl_elem_id_t *id;
	snd_ctl_elem_info_t *info;
	snd_ctl_elem_value_t *val;

	if (snd_hctl_open(&hctl, argv[1], 0) < 0) { perror("open"); return 1; }
	if (snd_hctl_load(hctl) < 0) { perror("load"); return 1; }

	snd_ctl_elem_id_alloca(&id);
	for (snd_hctl_elem_t *e = snd_hctl_first_elem(hctl); e; e = snd_hctl_elem_next(e)) {
		snd_hctl_elem_get_id(e, id);
		if (!strcmp(snd_ctl_elem_id_get_name(id), argv[2])) { elem = e; break; }
	}
	if (!elem) { fprintf(stderr, "no control '%s'\n", argv[2]); return 1; }

	snd_ctl_elem_info_alloca(&info);
	snd_ctl_elem_value_alloca(&val);
	snd_hctl_elem_info(elem, info);

	snd_ctl_elem_type_t type = snd_ctl_elem_info_get_type(info);
	unsigned n = snd_ctl_elem_info_get_count(info);

	if (type == SND_CTL_ELEM_TYPE_ENUMERATED) {
		unsigned items = snd_ctl_elem_info_get_items(info);
		if (!strcmp(argv[3], "--list")) {
			for (unsigned i = 0; i < items; i++) {
				snd_ctl_elem_info_set_item(info, i);
				snd_hctl_elem_info(elem, info);
				snd_ctl_elem_info_set_item(info, i);
				printf("  [%u] %s\n", i, snd_ctl_elem_info_get_item_name(info));
			}
			return 0;
		}
		unsigned found = items;
		if (argv[3][0] == '#') {
			found = (unsigned)atoi(argv[3] + 1);
		} else {
			for (unsigned i = 0; i < items && found == items; i++) {
				snd_ctl_elem_info_set_item(info, i);
				snd_hctl_elem_info(elem, info);
				snd_ctl_elem_info_set_item(info, i);
				const char *nm = snd_ctl_elem_info_get_item_name(info);
				if (nm && !strcasecmp(nm, argv[3]))
					found = i;
			}
		}
		if (found >= items) { fprintf(stderr, "no item '%s' on %s\n", argv[3], argv[2]); return 1; }
		snd_hctl_elem_read(elem, val);
		for (unsigned i = 0; i < n; i++)
			snd_ctl_elem_value_set_enumerated(val, i, found);
	} else if (type == SND_CTL_ELEM_TYPE_INTEGER) {
		long min = snd_ctl_elem_info_get_min(info);
		long max = snd_ctl_elem_info_get_max(info);
		snd_hctl_elem_read(elem, val);
		char buf[256];
		snprintf(buf, sizeof(buf), "%s", argv[3]);
		char *tok = strtok(buf, ",");
		for (unsigned i = 0; i < n; i++) {
			long v = tok ? strtol(tok, NULL, 0) : snd_ctl_elem_value_get_integer(val, i);
			if (v < min) v = min;
			if (v > max) v = max;
			snd_ctl_elem_value_set_integer(val, i, v);
			if (tok) tok = strtok(NULL, ",");
		}
	} else if (type == SND_CTL_ELEM_TYPE_BOOLEAN) {
		snd_hctl_elem_read(elem, val);
		int v = atoi(argv[3]) ? 1 : 0;
		for (unsigned i = 0; i < n; i++)
			snd_ctl_elem_value_set_boolean(val, i, v);
	} else {
		fprintf(stderr, "%s: unsupported control type\n", argv[2]);
		return 1;
	}

	if (snd_hctl_elem_write(elem, val) < 0) { perror("write"); return 1; }
	snd_hctl_close(hctl);
	return 0;
}
