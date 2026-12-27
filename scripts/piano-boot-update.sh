#!/bin/bash
# SPDX-License-Identifier: BSD-2-Clause-Patent
# Safe on-tablet BOOT.BIN updater: verifies PE/MZ magic + size + SHA-256,
# preserves existing EFI/DARWIN/BOOT.BIN.PREV by default, and performs atomic swap.
set -euo pipefail

usage() {
    cat <<'EOF'
Usage:
  piano-boot-update <new-BOOT.BIN> [--sha256 <hex>] [--update-prev] [--dry-run] [--esp-dir <dir>] [--allow-small]
  piano-boot-update --rollback [--dry-run] [--esp-dir <dir>]
EOF
}

sha256_file() {
    if command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        sha256sum "$1" | awk '{print $1}'
    fi
}

magic_hex() {
    od -An -tx1 -N2 "$1" | tr -d ' \n'
}

SRC=""
EXPECT_SHA=""
UPDATE_PREV=0
DRY_RUN=0
ROLLBACK=0
ESP_DIR=""
ALLOW_SMALL=0

while [ $# -gt 0 ]; do
    case "$1" in
        --sha256) EXPECT_SHA="${2:?missing --sha256 value}"; shift 2 ;;
        --update-prev) UPDATE_PREV=1; shift ;;
        --dry-run) DRY_RUN=1; shift ;;
        --rollback) ROLLBACK=1; shift ;;
        --esp-dir) ESP_DIR="${2:?missing --esp-dir value}"; shift 2 ;;
        --allow-small) ALLOW_SMALL=1; shift ;;
        -h|--help) usage; exit 0 ;;
        -*) echo "Unknown option: $1" >&2; usage; exit 2 ;;
        *)
            if [ -n "$SRC" ]; then
                echo "Unexpected extra argument: $1" >&2
                exit 2
            fi
            SRC="$1"
            shift
            ;;
    esac
done

if [ "$ROLLBACK" -eq 0 ] && [ -z "$SRC" ]; then
    usage
    exit 2
fi

if [ "$ROLLBACK" -eq 0 ]; then
    [ -f "$SRC" ] || { echo "ERROR: source file not found: $SRC" >&2; exit 1; }
    SIZE=$(wc -c < "$SRC" | tr -d ' ')
    if [ "$ALLOW_SMALL" -eq 0 ] && [ "$SIZE" -lt 52428800 ]; then
        echo "ERROR: $SRC is too small ($SIZE bytes < 50 MiB); pass --allow-small to override" >&2
        exit 1
    fi
    MAG=$(magic_hex "$SRC")
    if [ "$MAG" != "4d5a" ]; then
        echo "ERROR: $SRC does not start with PE/MZ magic (got 0x$MAG)" >&2
        exit 1
    fi
    SRC_SHA=$(sha256_file "$SRC")
    if [ -n "$EXPECT_SHA" ]; then
        EXPECT_LOWER=$(printf '%s' "$EXPECT_SHA" | tr 'A-F' 'a-f')
        if [ "$SRC_SHA" != "$EXPECT_LOWER" ]; then
            echo "ERROR: SHA-256 mismatch: expected $EXPECT_LOWER, got $SRC_SHA" >&2
            exit 1
        fi
    fi
    echo "Source: $SRC ($SIZE bytes, sha256=$SRC_SHA)"
fi

MOUNT_TMP=""
MOUNTED_DEV=""
cleanup() {
    if [ -n "$MOUNTED_DEV" ] && [ -n "$MOUNT_TMP" ]; then
        diskutil unmount "$MOUNT_TMP" >/dev/null 2>&1 || true
    fi
    if [ -n "$MOUNT_TMP" ] && [ -d "$MOUNT_TMP" ]; then
        rmdir "$MOUNT_TMP" >/dev/null 2>&1 || true
    fi
}
trap cleanup EXIT

if [ -z "$ESP_DIR" ]; then
    command -v diskutil >/dev/null 2>&1 || { echo "ERROR: diskutil not found; pass --esp-dir" >&2; exit 1; }
    DEV=$(diskutil list | awk '/esp_piano|EFI/ {print $NF; exit}')
    [ -n "$DEV" ] || { echo "ERROR: could not find esp_piano / EFI partition" >&2; exit 1; }
    EXISTING_MNT=$(diskutil info "$DEV" | awk -F': *' '/Mount Point:/ {print $2}')
    if [ -n "$EXISTING_MNT" ] && [ "$EXISTING_MNT" != "Not applicable (no file system)" ]; then
        ESP_DIR="$EXISTING_MNT"
    else
        MOUNT_TMP=$(mktemp -d /tmp/piano-esp.XXXXXX)
        diskutil mount -mountPoint "$MOUNT_TMP" "$DEV" >/dev/null
        MOUNTED_DEV="$DEV"
        ESP_DIR="$MOUNT_TMP"
    fi
fi

DARWIN_DIR="$ESP_DIR/EFI/DARWIN"
CUR_BIN="$DARWIN_DIR/BOOT.BIN"
PREV_BIN="$DARWIN_DIR/BOOT.BIN.PREV"
NEW_BIN="$DARWIN_DIR/BOOT.BIN.NEW"

if [ "$ROLLBACK" -eq 1 ]; then
    [ -s "$PREV_BIN" ] || { echo "ERROR: $PREV_BIN missing or empty; cannot rollback" >&2; exit 1; }
    PREV_SHA=$(sha256_file "$PREV_BIN")
    echo "Rollback source: $PREV_BIN (sha256=$PREV_SHA)"
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] would atomically restore $PREV_BIN -> $CUR_BIN"
        exit 0
    fi
    cp -f "$PREV_BIN" "$NEW_BIN"
    sync
    NEW_SHA=$(sha256_file "$NEW_BIN")
    [ "$NEW_SHA" = "$PREV_SHA" ] || { rm -f "$NEW_BIN"; echo "ERROR: staged rollback SHA-256 mismatch" >&2; exit 1; }
    mv -f "$NEW_BIN" "$CUR_BIN"
    sync
    FINAL_SHA=$(sha256_file "$CUR_BIN")
    [ "$FINAL_SHA" = "$PREV_SHA" ] || { echo "ERROR: post-mv SHA-256 mismatch" >&2; exit 1; }
    echo "PASS: rolled back $CUR_BIN (sha256=$FINAL_SHA)"
    exit 0
fi

[ -d "$DARWIN_DIR" ] || {
    if [ "$DRY_RUN" -eq 1 ]; then
        echo "[dry-run] would create $DARWIN_DIR"
    else
        mkdir -p "$DARWIN_DIR"
    fi
}

if [ "$DRY_RUN" -eq 1 ]; then
    if [ -f "$CUR_BIN" ]; then
        if [ ! -f "$PREV_BIN" ] || [ "$UPDATE_PREV" -eq 1 ]; then
            echo "[dry-run] would back up $CUR_BIN -> $PREV_BIN"
        else
            echo "[dry-run] would preserve existing $PREV_BIN"
        fi
    fi
    echo "[dry-run] would stage $SRC -> $NEW_BIN, verify sha256=$SRC_SHA, and atomically move to $CUR_BIN"
    exit 0
fi

if [ -f "$CUR_BIN" ]; then
    if [ ! -f "$PREV_BIN" ] || [ "$UPDATE_PREV" -eq 1 ]; then
        CUR_SHA=$(sha256_file "$CUR_BIN")
        cp -f "$CUR_BIN" "$PREV_BIN"
        sync
        PREV_SHA=$(sha256_file "$PREV_BIN")
        [ "$PREV_SHA" = "$CUR_SHA" ] || { echo "ERROR: backup SHA-256 mismatch for $PREV_BIN" >&2; exit 1; }
        echo "Backed up current BOOT.BIN -> $PREV_BIN (sha256=$PREV_SHA)"
    else
        echo "Preserving existing fallback: $PREV_BIN"
    fi
fi

cp -f "$SRC" "$NEW_BIN"
sync
NEW_SHA=$(sha256_file "$NEW_BIN")
[ "$NEW_SHA" = "$SRC_SHA" ] || { rm -f "$NEW_BIN"; echo "ERROR: staged BOOT.BIN.NEW SHA-256 mismatch" >&2; exit 1; }
mv -f "$NEW_BIN" "$CUR_BIN"
sync
FINAL_SHA=$(sha256_file "$CUR_BIN")
[ "$FINAL_SHA" = "$SRC_SHA" ] || { echo "ERROR: final BOOT.BIN SHA-256 mismatch" >&2; exit 1; }
echo "PASS: updated $CUR_BIN (sha256=$FINAL_SHA)"
