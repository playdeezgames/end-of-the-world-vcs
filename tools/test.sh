#!/usr/bin/env bash
# Builds the cartridge, then plays it in the VCS Emulator beside the real game's rules. test.sh [picture folder]
set -euo pipefail
cd "$(dirname "$0")/.."
python3 tools/build.py
odin build test -collection:vcs=../vcs-emulator -collection:tggd=../tggd-20seconds/src -o:speed -out:build/play.bin
# Five parts side by side: the six endings (with pictures, if wanted), and four seeds of random play (RUNS games each, 2 if not set).
jobs=
build/play.bin 0 0 "$@" & jobs="$!"
for seed in 1 2 3 4; do build/play.bin "${RUNS:-2}" $seed & jobs="$jobs $!"; done
bad=0
for job in $jobs; do wait "$job" || bad=1; done
exit $bad
