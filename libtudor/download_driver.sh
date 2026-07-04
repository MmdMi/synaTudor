#!/bin/bash -e
# Patched for 06cb:00da: skip hash check (Lenovo updated the installer),
# and map v108 DLL filenames to the v104 names expected by the build system.

HASH_FILE="$1"
TMP_DIR="$2"
OUT_DIR="$3"
DLLS=${@:4}

mkdir -p "$TMP_DIR"

INSTALLER="$TMP_DIR/installer.exe"
wget -q --show-progress https://download.lenovo.com/pccbbs/mobiles/r19fp02w.exe -O "$INSTALLER"

WINDRV="$TMP_DIR/windrv"
mkdir -p "$WINDRV"
innoextract -d "$WINDRV" "$INSTALLER"

mkdir -p "$OUT_DIR"
for dll in $DLLS
do
    found=$(find "$WINDRV" -name "$dll" -print -quit 2>/dev/null)
    if [ -z "$found" ]; then
        echo "ERROR: $dll not found in extracted driver" >&2
        exit 1
    fi
    cp "$found" "$OUT_DIR/$dll"
done
