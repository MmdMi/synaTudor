#!/usr/bin/env bash
# Install or update the synaTudor fingerprint driver (06cb:00be / 06cb:00da).
#
# Usage: ./install.sh [--pull] [--clean] [--no-deps] [--no-test]
#   --pull     git pull (fast-forward only) before building
#   --clean    delete the build directory and configure from scratch
#   --no-deps  skip the apt dependency check
#   --no-test  skip the fprintd-verify prompt at the end
#
# Run it as your normal user: it builds without root and uses sudo only to
# install packages, install the driver and restart the services.

set -euo pipefail

PREFIX=/usr
REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BUILD_DIR="$REPO_DIR/build"

DEPS=(
    meson ninja-build gcc pkg-config wget innoextract
    libssl-dev libusb-1.0-0-dev libcap-dev libseccomp-dev
    libglib2.0-dev libdbus-1-dev libgusb-dev libjson-glib-dev
    libfprint-2-tod-dev systemd-dev
)

PULL=0 CLEAN=0 CHECK_DEPS=1 TEST=1
for arg in "$@"; do
    case "$arg" in
        --pull) PULL=1 ;;
        --clean) CLEAN=1 ;;
        --no-deps) CHECK_DEPS=0 ;;
        --no-test) TEST=0 ;;
        -h|--help) sed -n '2,11p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) echo "Unknown option: $arg (see --help)" >&2; exit 2 ;;
    esac
done

if [ -t 1 ]; then B=$'\e[1m' G=$'\e[32m' Y=$'\e[33m' R=$'\e[31m' N=$'\e[0m'; else B= G= Y= R= N=; fi
step() { echo; echo "${B}==> $*${N}"; }
ok()   { echo "${G}  ✓ $*${N}"; }
warn() { echo "${Y}  ! $*${N}"; }
die()  { echo "${R}  ✗ $*${N}" >&2; exit 1; }

[ "$(id -u)" -ne 0 ] || die "Run this as your normal user, not with sudo (it asks for sudo when needed)."
command -v sudo >/dev/null || die "sudo is required."
cd "$REPO_DIR"
[ -f meson.build ] && [ -d libtudor ] || die "Run this from the synaTudor repository."

# --- Source -------------------------------------------------------------------
step "Source"
if git rev-parse --git-dir >/dev/null 2>&1; then
    if [ "$PULL" -eq 1 ]; then
        git pull --ff-only || die "git pull failed (local changes or diverged branch?)."
    fi
    ok "branch $(git branch --show-current 2>/dev/null || echo '?') @ $(git rev-parse --short HEAD)"
    git diff --quiet HEAD -- 2>/dev/null || warn "you have uncommitted changes; they will be built too"
fi

# --- Dependencies -------------------------------------------------------------
if [ "$CHECK_DEPS" -eq 1 ]; then
    step "Build dependencies"
    missing=()
    for pkg in "${DEPS[@]}"; do
        dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null | grep -q "install ok installed" || missing+=("$pkg")
    done
    if [ "${#missing[@]}" -gt 0 ]; then
        echo "  Missing: ${missing[*]}"
        sudo apt-get install -y "${missing[@]}"
    fi
    ok "all present"
fi

# --- Build --------------------------------------------------------------------
step "Build"
[ "$CLEAN" -eq 1 ] && rm -rf "$BUILD_DIR"
if [ -f "$BUILD_DIR/build.ninja" ]; then
    meson setup --reconfigure "$BUILD_DIR" --prefix="$PREFIX" >/dev/null
else
    meson setup "$BUILD_DIR" --prefix="$PREFIX"
fi
ninja -C "$BUILD_DIR"
ok "built in $BUILD_DIR"

# --- Install ------------------------------------------------------------------
step "Install (prefix $PREFIX)"
had_enrolled=$(fprintd-list "$USER" 2>/dev/null | grep -c ' - #' || true)
sudo ninja -C "$BUILD_DIR" install >/dev/null
ok "installed"

# --- Restart ------------------------------------------------------------------
# The host process outlives fprintd, so the old binary keeps running until it is killed.
step "Restart services"
sudo systemctl stop fprintd.service 2>/dev/null || true
sudo systemctl stop tudor-host-launcher.service 2>/dev/null || true
sudo pkill -x tudor_host 2>/dev/null || true
sudo systemctl daemon-reload
sudo udevadm control --reload-rules
sudo udevadm trigger --subsystem-match=usb --attr-match=idVendor=06cb || true
ok "old driver stopped; fprintd starts again on demand"

# --- Check --------------------------------------------------------------------
step "Check"
if lsusb 2>/dev/null | grep -qiE '06cb:(00be|00da)'; then
    ok "sensor found: $(lsusb | grep -ioE '06cb:(00be|00da)')"
else
    warn "no supported Synaptics sensor (06cb:00be/00da) found on USB"
fi

if out=$(fprintd-list "$USER" 2>&1); then
    now_enrolled=$(grep -c ' - #' <<<"$out" || true)
    grep -m1 -E '^Fingerprints for user' <<<"$out" | sed 's/^/  /' || true
    ok "$now_enrolled enrolled finger(s)"
    if [ "${had_enrolled:-0}" -gt 0 ] && [ "$now_enrolled" -lt "$had_enrolled" ]; then
        warn "fewer fingers than before ($had_enrolled → $now_enrolled)"
    fi
else
    warn "fprintd-list failed:"; sed 's/^/    /' <<<"$out"
    echo "  Logs: journalctl -t tudor_host_launcher -t fprintd -b"
    exit 1
fi

if [ "$TEST" -eq 1 ] && [ "${now_enrolled:-0}" -gt 0 ] && [ -t 0 ]; then
    echo
    read -r -p "Test with fprintd-verify now? [Y/n] " ans
    if [[ ! "$ans" =~ ^[Nn] ]]; then
        since=$(date '+%Y-%m-%d %H:%M:%S')
        fprintd-verify || true
        if journalctl -q --since "$since" -t tudor_host_launcher -t fprintd 2>/dev/null \
                | grep -qE '\[ERR\]|process died'; then
            warn "errors during the test:"
            journalctl -q --since "$since" -t tudor_host_launcher -t fprintd | grep -E '\[ERR\]|\[WRN\]|died' | sed 's/^/    /'
        else
            ok "no driver errors logged during the test"
        fi
    fi
elif [ "${now_enrolled:-0}" -eq 0 ]; then
    echo "  Enroll a finger with: fprintd-enroll"
fi

echo
echo "${G}${B}Done.${N} Update later with: ./install.sh --pull"
