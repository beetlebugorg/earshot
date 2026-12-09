#!/bin/sh
# SPDX-License-Identifier: AGPL-3.0-or-later
# Runs the checks of tests/earshot.tcl on app/main.tcl
# in ztk --headless, with a WAV file in place of the microphone and the
# model whisper-tiny (154 MB) in a cache folder of its own: CACHE, or a
# temp folder. A cache with no whisper-tiny gets it from Hugging Face
# first. The WAV file is WAV, or a sentence that `say` speaks on macOS.
# A ReleaseFast ztk gives the live text in a few seconds; a Debug ztk
# takes about a minute. With OUT, the pictures of the steps go there.
# Use: tests/run-tests.sh [ztk program] [CACHE] [WAV] [OUT]
set -eu
root="$(cd "$(dirname "$0")/.." && pwd)"
ztk="${1:-$(command -v ztk || true)}"
[ -x "$ztk" ] || { echo "SKIP: put ztk on the PATH, or give its path"; exit 77; }
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
cache="${2:-$tmp/cache}"
wav="${3:-}"
net='allow=huggingface.co:443,*.hf.co:443'
allow=socket,audio,mic,file,channels,clock
if [ -z "$wav" ]; then
    command -v say > /dev/null || { echo "SKIP: give a WAV file (16-bit, mono, 16 kHz), or run on macOS for say"; exit 77; }
    wav="$tmp/speech.wav"
    say -o "$wav" --data-format=LEI16@16000 "The quick brown fox jumps over the lazy dog. Then it takes a nap in the sun."
fi
if [ ! -f "$cache/whisper-tiny/model.safetensors" ]; then
    mkdir -p "$cache"
    printf 'package require ztcl::speech\nztcl::speech cache {%s}\nztcl::speech fetch whisper-tiny\nexit\n' "$cache" > "$tmp/fetch.tcl"
    "$ztk" --headless --allow socket --net "$net" "$tmp/fetch.tcl" || { echo "SKIP: no network for whisper-tiny"; exit 77; }
fi
shots=""
if [ $# -ge 4 ]; then mkdir -p "$4"; shots="$4"; fi
code=0
# ztk run reads ztcl.project, so the run has the capabilities of the
# project file and no other.
(cd "$root" && "$ztk" run --headless --size 760x640 --allow "$allow" --net "$net" -- \
    -cache "$cache" -config "$tmp/config" -wav "$wav" -scheme light \
    -test "$root/tests/earshot.tcl" ${shots:+-shots "$shots"}) > "$tmp/out.txt" 2>&1 || code=$?
cat "$tmp/out.txt"
# An error in the test file ends no run by itself: the last line says
# that each check ran.
if [ $code -ne 0 ] || ! grep -q '^earshot.tcl: done$' "$tmp/out.txt"; then
    echo "FAIL: run-tests.sh (status $code)"
    exit 1
fi
echo "run-tests.sh: passed"
