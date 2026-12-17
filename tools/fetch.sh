#!/bin/bash
# Download, verify and unpack one pinned toolchain while building a Docker image.
# Usage: fetch URL SHA256 DEST [TAR_OPTION...]
# The archive's top-level directory is dropped; a .jar is stored at DEST as it is.
set -euo pipefail

url="$1" sha="$2" dest="$3"
shift 3
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

curl -fsSL --retry 5 --retry-all-errors -o "$tmp/file" "$url"
echo "$sha  $tmp/file" | sha256sum -c --quiet -
case "$url" in
    *.jar)
        mkdir -p "$(dirname "$dest")"
        install -m 644 "$tmp/file" "$dest" ;;
    *.zip)
        mkdir "$tmp/out"
        unzip -q "$tmp/file" -d "$tmp/out"
        mv "$tmp"/out/* "$dest" ;;
    *)
        mkdir -p "$dest"
        tar xf "$tmp/file" --warning=no-unknown-keyword -C "$dest" --strip-components=1 --no-same-owner "$@" ;;
esac
