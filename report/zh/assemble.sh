#!/usr/bin/env bash
# 組裝中文版 report.tex:preamble + part1..8 + \end{document}
# 用法: ./report/zh/assemble.sh
set -euo pipefail
cd "$(dirname "$0")/.."

OUT=report.tex
{
  cat zh/preamble.tex
  for p in part1-intro part2-background-related part3-methodology part4-chains \
           part5-matrix part6-vmscape part7-discussion part8-bib; do
    cat "zh/${p}.tex"
    echo
  done
  printf '\\end{document}\n'
} > "$OUT"

echo "[assemble] wrote $OUT ($(wc -l < "$OUT") lines)"
grep -c 'cite{' "$OUT" || true
tectonic "$OUT" 2>&1 | grep -E '^note: Writing|^error' || true
ls -la report.pdf
