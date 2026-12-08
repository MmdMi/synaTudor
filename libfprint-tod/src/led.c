#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <limits.h>
#include "led.h"

#ifndef LED_CLASS_DIR
#define LED_CLASS_DIR "/sys/class/leds"
#endif
#define DEFAULT_LED "tpacpi::power"
#define BLINK_INTERVAL_MS 500

//LED resolved once per process: its brightness file and the value meaning "on"
static enum { LED_UNPROBED, LED_AVAILABLE, LED_UNAVAILABLE } led_state = LED_UNPROBED;
static char led_brightness_path[PATH_MAX];
static int led_on_value;

static bool read_int(const char *path, int *out) {
    FILE *f = fopen(path, "r");
    if(!f) return false;
    bool ok = fscanf(f, "%d", out) == 1;
    fclose(f);
    return ok;
}

static bool write_brightness(int value) {
    FILE *f = fopen(led_brightness_path, "w");
    if(!f) return false;
    bool ok = fprintf(f, "%d\n", value) > 0;
    ok = (fclose(f) == 0) && ok;
    return ok;
}

static bool probe_led(void) {
    if(led_state != LED_UNPROBED) return led_state == LED_AVAILABLE;
    led_state = LED_UNAVAILABLE;

    const char *name = g_getenv("TUDOR_LED");
    if(!name || !*name) name = DEFAULT_LED;
    if(strcmp(name, "none") == 0) {
        g_debug("Tudor LED blinking disabled by TUDOR_LED=none");
        return false;
    }
    if(strchr(name, '/')) {
        g_warning("Invalid TUDOR_LED '%s': expected an LED name from /sys/class/leds", name);
        return false;
    }

    //Resolve the class symlink to the real /sys/devices path: fprintd's unit only
    //makes /sys/devices writable (ReadWritePaths) under ProtectKernelTunables
    g_autofree char *class_path = g_strdup_printf(LED_CLASS_DIR "/%s", name);
    char dev_path[PATH_MAX];
    if(!realpath(class_path, dev_path)) {
        g_debug("No LED '%s' found, not blinking", name);
        return false;
    }

    g_autofree char *max_path = g_strdup_printf("%s/max_brightness", dev_path);
    int max_brightness;
    if(!read_int(max_path, &max_brightness) || max_brightness <= 0) max_brightness = 1;

    if(snprintf(led_brightness_path, sizeof(led_brightness_path), "%s/brightness", dev_path) >= (int) sizeof(led_brightness_path)) return false;

    //Some drivers (e.g. thinkpad_acpi) can't read the LED's real state back and
    //report 0 while it is lit, so restore to "on": these LEDs are on while the
    //system runs.
    led_on_value = max_brightness;

    led_state = LED_AVAILABLE;
    g_info("Tudor LED: blinking '%s' while waiting for a finger", name);
    return true;
}

static gboolean blink_tick(gpointer user_data) {
    FpiDeviceTudor *tdev = FPI_DEVICE_TUDOR(user_data);

    tdev->led_lit = !tdev->led_lit;
    if(!write_brightness(tdev->led_lit ? led_on_value : 0)) {
        g_warning("Can't write %s: %s - disabling LED blinking", led_brightness_path, g_strerror(errno));
        led_state = LED_UNAVAILABLE;
        tdev->led_blink_src = 0;
        return G_SOURCE_REMOVE;
    }
    return G_SOURCE_CONTINUE;
}

void tudor_led_blink_start(FpiDeviceTudor *tdev) {
    if(tdev->led_blink_src != 0 || !probe_led()) return;

    tdev->led_lit = true;
    blink_tick(tdev); //Switch off right away so the blinking starts immediately
    if(led_state != LED_AVAILABLE) return;
    tdev->led_blink_src = g_timeout_add(BLINK_INTERVAL_MS, blink_tick, tdev);
}

void tudor_led_blink_stop(FpiDeviceTudor *tdev) {
    if(tdev->led_blink_src == 0) return;

    g_source_remove(tdev->led_blink_src);
    tdev->led_blink_src = 0;
    tdev->led_lit = true;
    if(!write_brightness(led_on_value)) g_warning("Can't restore %s: %s", led_brightness_path, g_strerror(errno));
}
