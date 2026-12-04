#!/bin/bash
# Prints the folder of an arm64 (aarch64) system root for cross-building Calendar Desk on an x86_64 computer, making it first when
# missing: the C library, libstdc++, zlib and ICU of Ubuntu 24.04 for arm64, taken from a throw-away container run through qemu
# (binfmt qemu-aarch64 must be registered with the F flag). Nothing is installed on this computer; the image is removed afterwards
# unless it was there before. Made once (about 7 minutes), then reused.
#   packaging/make-sysroot-arm64.sh          env: SYSROOT_CACHE (default ~/.cache/calendar-desk-build), DOCKER (default docker)
set -euo pipefail
cache=${SYSROOT_CACHE:-$HOME/.cache/calendar-desk-build}; docker=${DOCKER:-docker}
pkgs="libc6-dev libstdc++-13-dev libgcc-13-dev zlib1g-dev libicu74"
dir="$cache/sysroot-arm64-noble"; stamp="$dir/.calendar-desk-sysroot"
if [ -f "$stamp" ] && [ "$(cat "$stamp")" = "$pkgs" ]; then echo "$dir"; exit 0; fi
# the arm64 image of ubuntu:24.04, by digest (pulling the tag for another CPU would retag this computer's ubuntu:24.04)
digest=$("$docker" manifest inspect ubuntu:24.04 | python3 -c 'import json,sys; print([m["digest"] for m in json.load(sys.stdin)["manifests"] if m["platform"].get("architecture")=="arm64"][0])')
ref="ubuntu@$digest"; had=$("$docker" image inspect "$ref" >/dev/null 2>&1 && echo yes || echo no)
name="cd-sysroot-$$"; tmp="$dir.tmp.$$"
trap '"$docker" rm -f "$name" >/dev/null 2>&1 || true; rm -rf "$tmp"; [ "$had" = yes ] || "$docker" rmi "$ref" >/dev/null 2>&1 || true' EXIT
"$docker" run --name "$name" --platform linux/arm64 "$ref" bash -c \
  "apt-get update -qq >/dev/null && DEBIAN_FRONTEND=noninteractive apt-get install -y -qq --no-install-recommends $pkgs >/dev/null" >&2
mkdir -p "$tmp"; "$docker" export "$name" | tar -x -C "$tmp" usr lib 2>/dev/null || "$docker" export "$name" | tar -x -C "$tmp" usr
rm -rf "$dir"; mv "$tmp" "$dir"; echo "$pkgs" > "$stamp"
echo "$dir"
