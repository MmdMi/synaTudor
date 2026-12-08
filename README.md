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

## Usage (CLI)

```sh
sudo tudor_cli /var/lib/tudor/data.db -P0x00da
```

Type `y` at the warning prompt, then use the interactive CLI to enroll
and verify fingerprints.

## Building / Installation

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

### PAM (sudo)

```sh
sudo cp pam/sudo /etc/pam.d/sudo
```

## Credits

- [Popax21/synaTudor](https://github.com/Popax21/synaTudor) — original reverse-engineered driver
- [francescomcrtl/synaptics-00da-linux](https://github.com/francescomcrtl/synaptics-00da-linux) — 06cb:00da patches
