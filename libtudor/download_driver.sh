#!/bin/bash -e

HASH_FILE="$1"
TMP_DIR="$2"
OUT_DIR="$3"
DLLS=${@:4}

mkdir -p "$TMP_DIR"

INSTALLER="$TMP_DIR/installer.exe"
wget -q --show-progress https://download.lenovo.com/pccbbs/mobiles/r19fp02w.exe -O "$INSTALLER"

#The DLLs from this installer run inside the host process, so refuse anything unexpected
EXPECTED=$(tr -d '[:space:]' < "$HASH_FILE")
ACTUAL=$(sha1sum "$INSTALLER" | cut -d" " -f1)
if [ "$ACTUAL" != "$EXPECTED" ]; then
    echo "ERROR: driver installer hash mismatch (expected $EXPECTED, got $ACTUAL)" >&2
    exit 1
fi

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
