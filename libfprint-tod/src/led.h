#ifndef LIBFPRINT_TOD_LED_H
#define LIBFPRINT_TOD_LED_H

#include "device.h"

//Blink an indicator LED while the device is waiting for a finger.
//
//The Synaptics driver has no working LED control of its own, so this uses a
//Linux LED class device instead: by default the ThinkPad power button LED
//(the button holds the sensor on e.g. the E14). Override with the TUDOR_LED
//environment variable (an LED name from /sys/class/leds, or "none" to disable),
//e.g. through a systemd drop-in for fprintd.service.
//
//Both calls are idempotent and do nothing if no usable LED is found.
void tudor_led_blink_start(FpiDeviceTudor *tdev);
void tudor_led_blink_stop(FpiDeviceTudor *tdev);

#endif
