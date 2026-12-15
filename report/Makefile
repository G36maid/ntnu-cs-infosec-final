# Final report build — engines fixed to tectonic (see ../AGENTS.md)
TEC := tectonic

.PHONY: all en zh clean watch-en watch-zh

all: en zh

en: report-en.pdf

zh: report.pdf

report-en.pdf: report-en.tex
	$(TEC) report-en.tex

report.pdf: report.tex $(wildcard zh/*.tex)
	./zh/assemble.sh

watch-en:
	$(TEC) -w report-en.tex

watch-zh:
	while true; do $(MAKE) --no-print-directory zh; sleep 5; done

clean:
	rm -f report.pdf report-en.pdf
