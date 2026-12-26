# Functional Guix system configuration.
#
#   make preflight      static invariants from past failures (stdlib
#                       python3, seconds, no Guix needed)
#   make check          run the pipeline tests (via guix shell, so
#                       (gnu ...) modules resolve)
#   make build          build all four machine instantiations
#   make vm             build a VM image of the ThinkPad config
#   make build-<name>   build one machine, e.g. make build-cyberia
#   make home           reconfigure Guix Home from config/home/ajbeckett.scm
#   make home-build     build the home environment without installing it
#   make manual         compile DOCUMENTATION.org to DOCUMENTATION.pdf
#                       (pandoc + typst; see below)

GUILE  ?= guile
GUIX   ?= guix
PANDOC ?= pandoc
TYPST  ?= typst

SYSTEMS = cyberia thinkpad-t450s nvidia-crt alienware-15r1

.PHONY: preflight check build vm home home-build manual $(addprefix build-,$(SYSTEMS))

preflight:
	python3 tests/preflight.py .

check:
	$(GUIX) shell guile guix -- guile -L . tests/transforms-test.scm

build: $(addprefix build-,$(SYSTEMS))

build-%:
	$(GUIX) system -L . build config/systems/$*.scm

# grub-efi requires GPT, so `guix system vm' (MBR image) refuses;
# build a qcow2-gpt image instead (Manual, image example) and boot
# it with OVMF: qemu-system-x86_64 -enable-kvm -m 4096 \
#   -hda <image> -bios $(guix build ovmf-x86-64)/share/firmware/ovmf_x64.bin
vm:
	$(GUIX) system -L . image --image-type=qcow2-gpt config/systems/thinkpad-vm.scm

home:
	$(GUIX) home -L . reconfigure config/home/ajbeckett.scm

home-build:
	$(GUIX) home -L . build config/home/ajbeckett.scm

# The programming manual: Org -> typst (pandoc) -> PDF (typst).
# docs/manual-header.typ carries the page setup (A4, one reference
# entry per page).  Diagram PNGs in docs/diagrams/ are rendered
# from the PlantUML sources beside them (JRE + PlantUML jar,
# -Playout=smetana); the manual contains rendered diagrams only.
# On Guix, pandoc and typst are the package names to try first
# (unverified -- this target was exercised with downloaded
# pandoc 3.6.4 / typst 0.13.1 binaries, not Guix packages).
manual:
	guix shell pandoc typst perl -- $(MAKE) DOCUMENTATION.pdf

DOCUMENTATION.pdf: DOCUMENTATION.org docs/manual-header.typ $(wildcard docs/diagrams/*.png)
	$(PANDOC) DOCUMENTATION.org -H docs/manual-header.typ \
		-V papersize=a4 --toc --toc-depth=1 -o DOCUMENTATION.typ
	# Pandoc emits auto column widths; long table cells overflow
	# the page.  Force equal fractional columns so text wraps.
	perl -i -pe 's/columns: (\d+),/"columns: (".("1fr," x $$1)."),"/e' DOCUMENTATION.typ
	$(TYPST) compile DOCUMENTATION.typ DOCUMENTATION.pdf
	rm -f DOCUMENTATION.typ
