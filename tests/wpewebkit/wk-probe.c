/*
 * wk-probe.c - headless WPE WebKit probe for the Phase 13.6 gate.
 *
 *   wk-probe [-s shot.ppm] [-c rrggbb] [-t seconds] [-w W -h H] <uri> [<script>]
 *
 * Creates a web view on a WPEBackend-fdo exportable backend in SHM mode
 * (the web process draws with Mesa's software EGL into wl_shm buffers),
 * loads <uri>, and when the load has finished evaluates <script> (default:
 * document.title) in the page and prints "PROBE: js=<result>"; a result
 * that starts with "pending" is evaluated again every 500 ms (pages that
 * wait for workers or timers).  It keeps
 * the latest frame the web process exports; a few frames after the script
 * it writes that frame as a PPM (-s), prints the share of its pixels close
 * to a colour (-c: "PROBE: colour rrggbb NN%") and exits 0.  Load failures, web
 * process crashes and the timeout (-t, default 120 s) exit 1.
 */
#include <wpe/webkit.h>
#include <wpe/fdo.h>
#include <wpe/unstable/fdo-shm.h>
#include <wayland-server.h>

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static struct wpe_view_backend_exportable_fdo *exportable;
static GMainLoop *loop;
static WebKitWebView *view;
static const char *shot_path;
static const char *colour;
static const char *script = "document.title";
static int status = 1;
static int script_done;
static int frames, frames_after_script;
static guint8 *frame;		/* last frame, RGB */
static int frame_w, frame_h;

static void
quit(int rc)
{
	status = rc;
	g_main_loop_quit(loop);
}

static int
write_shot(void)
{
	FILE *f;

	if (!shot_path)
		return 1;
	if (!frame) {
		printf("PROBE: no frame to write\n");
		return 0;
	}
	f = fopen(shot_path, "wb");
	if (!f) {
		perror(shot_path);
		return 0;
	}
	fprintf(f, "P6\n%d %d\n255\n", frame_w, frame_h);
	fwrite(frame, 3, (size_t)frame_w * frame_h, f);
	fclose(f);
	printf("PROBE: wrote %s (%dx%d)\n", shot_path, frame_w, frame_h);
	return 1;
}

static void
print_colour_share(void)
{
	unsigned int r, g, b;
	size_t i, n = 0, total;

	if (!colour || !frame)
		return;
	if (sscanf(colour, "%2x%2x%2x", &r, &g, &b) != 3)
		return;
	total = (size_t)frame_w * frame_h;
	for (i = 0; i < total; i++) {
		const guint8 *d = frame + i * 3;
		if (abs(d[0] - (int)r) < 24 && abs(d[1] - (int)g) < 24 &&
		    abs(d[2] - (int)b) < 24)
			n++;
	}
	printf("PROBE: colour %s %d%%\n", colour, (int)(100 * n / total));
}

/* After the script: write the frame and stop (once). */
static void
finish(void)
{
	static int done;

	if (done++)
		return;
	print_colour_share();
	quit(script_done == 1 && write_shot() ? 0 : 1);
}

static void
export_shm_buffer(void *data, struct wpe_fdo_shm_exported_buffer *buffer)
{
	struct wl_shm_buffer *shm =
	    wpe_fdo_shm_exported_buffer_get_shm_buffer(buffer);
	int32_t w, h, stride, x, y;
	uint32_t fmt;
	const guint8 *p;

	(void)data;
	wl_shm_buffer_begin_access(shm);
	w = wl_shm_buffer_get_width(shm);
	h = wl_shm_buffer_get_height(shm);
	stride = wl_shm_buffer_get_stride(shm);
	fmt = wl_shm_buffer_get_format(shm);
	p = wl_shm_buffer_get_data(shm);
	if (fmt == WL_SHM_FORMAT_ARGB8888 || fmt == WL_SHM_FORMAT_XRGB8888) {
		if (w != frame_w || h != frame_h) {
			g_free(frame);
			frame = g_malloc((size_t)w * h * 3);
			frame_w = w;
			frame_h = h;
		}
		for (y = 0; y < h; y++)
			for (x = 0; x < w; x++) {
				const guint8 *s = p + (size_t)y * stride + x * 4;
				guint8 *d = frame + ((size_t)y * w + x) * 3;
				d[0] = s[2];	/* little endian B G R A */
				d[1] = s[1];
				d[2] = s[0];
			}
	} else if (frames == 0)
		printf("PROBE: unexpected shm format 0x%x\n", fmt);
	wl_shm_buffer_end_access(shm);
	wpe_view_backend_exportable_fdo_dispatch_release_shm_exported_buffer(
	    exportable, buffer);
	wpe_view_backend_exportable_fdo_dispatch_frame_complete(exportable);

	if (frames++ == 0)
		printf("PROBE: first frame %dx%d\n", w, h);
	if (script_done == 1 && ++frames_after_script == 3)
		finish();
}

static void
export_buffer_resource(void *data, struct wl_resource *resource)
{
	(void)data;
	(void)resource;
	printf("PROBE: got a non-SHM buffer (EGL/dmabuf path), unsupported\n");
	quit(1);
}

static const struct wpe_view_backend_exportable_fdo_client client = {
	.export_buffer_resource = export_buffer_resource,
	.export_shm_buffer = export_shm_buffer,
};

static gboolean
second_chance_shot(gpointer data)
{
	(void)data;
	/* No new frames after the script: the page was already drawn. */
	finish();
	return G_SOURCE_REMOVE;
}

static void js_done(GObject *, GAsyncResult *, gpointer);

static gboolean
evaluate(gpointer data)
{
	(void)data;
	webkit_web_view_evaluate_javascript(view, script, -1, NULL, NULL, NULL,
	    js_done, NULL);
	return G_SOURCE_REMOVE;
}

static void
js_done(GObject *object, GAsyncResult *result, gpointer data)
{
	GError *error = NULL;
	JSCValue *value;
	char *s;

	(void)data;
	value = webkit_web_view_evaluate_javascript_finish(
	    WEBKIT_WEB_VIEW(object), result, &error);
	if (!value) {
		printf("PROBE: js error: %s\n", error->message);
		g_error_free(error);
		script_done = 2;
		quit(1);
		return;
	}
	s = jsc_value_to_string(value);
	if (g_str_has_prefix(s, "pending")) {
		g_free(s);
		g_object_unref(value);
		g_timeout_add(500, evaluate, NULL);
		return;
	}
	printf("PROBE: js=%s\n", s);
	fflush(stdout);
	g_free(s);
	g_object_unref(value);
	script_done = 1;
	frames_after_script = 0;
	g_timeout_add_seconds(5, second_chance_shot, NULL);
}

static void
load_changed(WebKitWebView *v, WebKitLoadEvent event, gpointer data)
{
	(void)data;
	if (event == WEBKIT_LOAD_COMMITTED)
		printf("PROBE: committed %s\n", webkit_web_view_get_uri(v));
	if (event != WEBKIT_LOAD_FINISHED)
		return;
	printf("PROBE: load finished, title \"%s\"\n",
	    webkit_web_view_get_title(v) ? webkit_web_view_get_title(v) : "");
	fflush(stdout);
	evaluate(NULL);
}

static gboolean
load_failed(WebKitWebView *v, WebKitLoadEvent event, char *uri,
    GError *error, gpointer data)
{
	(void)v;
	(void)event;
	(void)data;
	printf("PROBE: load failed %s: %s\n", uri, error->message);
	quit(1);
	return TRUE;
}

static void
web_process_terminated(WebKitWebView *v, WebKitWebProcessTerminationReason r,
    gpointer data)
{
	(void)v;
	(void)data;
	printf("PROBE: web process terminated (%s)\n",
	    r == WEBKIT_WEB_PROCESS_CRASHED ? "crashed" :
	    r == WEBKIT_WEB_PROCESS_EXCEEDED_MEMORY_LIMIT ? "memory limit" :
	    "terminated by API");
	quit(1);
}

static gboolean
timeout(gpointer data)
{
	(void)data;
	printf("PROBE: timeout (frames %d, script %d)\n", frames, script_done);
	quit(1);
	return G_SOURCE_REMOVE;
}

int
main(int argc, char **argv)
{
	int w = 800, h = 600, secs = 120, c;
	struct wpe_view_backend *wpe_backend;
	WebKitWebViewBackend *backend;

	while ((c = getopt(argc, argv, "s:c:t:w:h:")) != -1)
		switch (c) {
		case 's': shot_path = optarg; break;
		case 'c': colour = optarg; break;
		case 't': secs = atoi(optarg); break;
		case 'w': w = atoi(optarg); break;
		case 'h': h = atoi(optarg); break;
		default:
			fprintf(stderr, "usage: wk-probe [-s shot.ppm] "
			    "[-c rrggbb] [-t secs] [-w W -h H] uri [script]\n");
			return 2;
		}
	if (optind >= argc)
		return 2;
	if (optind + 1 < argc)
		script = argv[optind + 1];
	setvbuf(stdout, NULL, _IOLBF, 0);

	if (!wpe_loader_init("libWPEBackend-fdo-1.0.so.1")) {
		printf("PROBE: wpe_loader_init failed\n");
		return 1;
	}
	if (!wpe_fdo_initialize_shm()) {
		printf("PROBE: wpe_fdo_initialize_shm failed\n");
		return 1;
	}
	loop = g_main_loop_new(NULL, FALSE);
	exportable = wpe_view_backend_exportable_fdo_create(&client, NULL, w, h);
	wpe_backend = wpe_view_backend_exportable_fdo_get_view_backend(exportable);
	backend = webkit_web_view_backend_new(wpe_backend,
	    (GDestroyNotify)wpe_view_backend_exportable_fdo_destroy, exportable);
	view = webkit_web_view_new(backend);
	wpe_view_backend_add_activity_state(wpe_backend,
	    wpe_view_activity_state_visible | wpe_view_activity_state_focused |
	    wpe_view_activity_state_in_window);
	g_signal_connect(view, "load-changed", G_CALLBACK(load_changed), NULL);
	g_signal_connect(view, "load-failed", G_CALLBACK(load_failed), NULL);
	g_signal_connect(view, "web-process-terminated",
	    G_CALLBACK(web_process_terminated), NULL);
	g_timeout_add_seconds(secs, timeout, NULL);
	printf("PROBE: loading %s\n", argv[optind]);
	webkit_web_view_load_uri(view, argv[optind]);
	g_main_loop_run(loop);
	printf("PROBE: exit %d (%d frames)\n", status, frames);
	return status;
}
