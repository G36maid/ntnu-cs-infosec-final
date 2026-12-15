#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "$0")" && pwd)"
OUT="$DIR/../../../env/guest/poc-fs/nvme-dif/payload"
mkdir -p "$(dirname "$OUT")"
gcc -O2 -Wall -static \
  -DJ_TARGET=${J_TARGET:--1} -DNEXP=${NEXP:-99} -DSLEEP_S=${SLEEP_S:-10} \
  -o "$OUT" "$DIR/payload.c"
ls -l "$OUT"
