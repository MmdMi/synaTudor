# Synaptics Tudor Driver Relinking Project (06cb:00da fork)

This is a fork of [synaTudor](https://github.com/Popax21/synaTudor) with
support for the **06cb:00da** Synaptics VSI 55D fingerprint sensor
(ThinkPad E15 Gen 2 and similar).

## Supported devices

| USB ID | Family | Status |
|--------|--------|--------|
| `06cb:00be` | Tudor (FM3463) | Supported (upstream) |
| `06cb:00da` | VSI 55D | Supported (this fork) |

## What's changed

- Added `06cb:00da` to the libfprint driver table and udev rules
- Implemented the UMDF 2.15 device property functions at WDF table slots 50–56 in `wdf/device.c`
- Fixed `GetModuleHandleA/W` NULL self-handle and `GetModuleHandleExW` FROM_ADDRESS lookup
- `FreeLibrary`/`FreeLibraryAndExitThread` no longer destroy the driver DLLs' own module handles
- A failed identify/verify capture is retried instead of crashing the host process
- Fixed timed waits on threads (`pthread_timedjoin_np` deadline)
- Added `base_addr`/`image_size` fields to `winmodule` struct
- Fixed `wdf_func_stub` calling convention (`__winfnc`)
- Added WDF loader pad function stubs
- Updated download script to work with the current Lenovo driver installer
- An indicator LED blinks while the sensor waits for a finger (see [LED indicator](#led-indicator))
- Added `install.sh` to build, install and restart everything in one step

## Usage (CLI)

```sh
sudo tudor_cli /var/lib/tudor/data.db -P0x00da
```

Type `y` at the warning prompt, then use the interactive CLI to enroll
and verify fingerprints.

## Quick install / update

On Debian/Ubuntu, run the install script as your normal user (it calls `sudo`
only when it has to):

```sh
./install.sh            # install, or rebuild and reinstall the current checkout
./install.sh --pull     # git pull (fast-forward only), then rebuild and reinstall
```

The script installs missing build dependencies with `apt`, builds into
`build/`, installs with prefix `/usr`, then stops `fprintd`, the host
launcher and any running `tudor_host` so the new binaries are picked up, and
reloads systemd and udev. It ends by checking that the sensor is on USB and
that `fprintd-list` works, and offers a test with `fprintd-verify`.

| Option | Effect |
|--------|--------|
| `--pull` | `git pull --ff-only` before building |
| `--clean` | Delete `build/` and configure from scratch |
| `--no-deps` | Skip the `apt` dependency check |
| `--no-test` | Skip the `fprintd-verify` prompt at the end |

If something fails, check the logs with
`journalctl -t tudor_host_launcher -t fprintd -b`.

## Manual build / installation

Depends on: `meson`, `ninja`, `pkg-config`, `innoextract`, `wget`,
`libusb-1.0`, `libssl-dev`, `libcap-dev`, `libseccomp-dev`, `libglib2.0-dev`,
`libdbus-1-dev`, `libudev-dev`, `libgusb-dev`, `libjson-glib-dev`,
`libfprint-2-tod-dev`.

```sh
sudo apt install meson ninja-build innoextract wget libusb-1.0-0-dev \
  libssl-dev libcap-dev libseccomp-dev libglib2.0-dev libdbus-1-dev \
  libudev-dev libgusb-dev libjson-glib-dev libfprint-2-tod-dev

meson setup build
cd build
ninja
sudo ninja install
sudo udevadm control --reload-rules && sudo udevadm trigger
sudo systemctl daemon-reload
sudo systemctl enable --now tudor-host-launcher
```

### Enroll

```sh
sudo tudor_cli /var/lib/tudor/data.db -P0x00da
```

### LED indicator

The Synaptics driver has no working LED control of its own, so while the
sensor waits for a finger (enroll, verify, identify) the libfprint driver
blinks a Linux LED class device instead. By default this is the ThinkPad power
button LED, `tpacpi::power`, since the power button holds the sensor on
models such as the E14. If that LED doesn't exist, nothing blinks.

To pick another LED (a name from `/sys/class/leds`) or turn blinking off, set
`TUDOR_LED` for `fprintd` with a systemd drop-in:

```sh
sudo systemctl edit fprintd.service
```

```ini
[Service]
Environment=TUDOR_LED=none
```

### PAM (sudo)

```sh
sudo cp pam/sudo /etc/pam.d/sudo
```

## Credits

- [Popax21/synaTudor](https://github.com/Popax21/synaTudor) — original reverse-engineered driver
- [francescomcrtl/synaptics-00da-linux](https://github.com/francescomcrtl/synaptics-00da-linux) — 06cb:00da patches
