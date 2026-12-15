# Final report build — engines fixed to tectonic (see ../AGENTS.md)
TEC := tectonic

.PHONY: all en zh clean watch-en watch-zh

all: en zh

en: report-en.pdf

zh: report.pdf

report-en.pdf: report-en.tex
	$(TEC) report-en.tex

report.pdf: report.tex
	$(TEC) report.tex

# NOTE: report.tex is the authoritative zh source (edited directly since the
# measured-results revision); zh/parts are the historical translation chunks.
# Rebuilding report.tex from zh/parts would revert those edits.

watch-en:
	$(TEC) -w report-en.tex

watch-zh:
	$(TEC) -w report.tex

clean:
	rm -f report.pdf report-en.pdf
