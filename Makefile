# Functional Guix system configuration.
#
#   make check          run the pipeline tests (via guix shell, so
#                       (gnu ...) modules resolve)
#   make build          build all four formed configs
#   make vm             build a VM image of the ThinkPad config
#   make build-<name>   build one formed config, e.g. make build-ryzen-gaming
#   make home           reconfigure Guix Home from config/home/ajbeckett.scm
#   make home-build     build the home environment without installing it

GUILE ?= guile
GUIX  ?= guix

SYSTEMS = thinkpad-t450s ryzen-gaming nvidia-crt alienware-r15

.PHONY: check build vm home home-build $(addprefix build-,$(SYSTEMS))

check:
	$(GUIX) shell guile guix -- guile -L . tests/transforms-test.scm

build: $(addprefix build-,$(SYSTEMS))

build-%:
	$(GUIX) system -L . build config/systems/$*.scm

vm:
	$(GUIX) system -L . vm config/systems/thinkpad-t450s.scm

home:
	$(GUIX) home -L . reconfigure config/home/ajbeckett.scm

home-build:
	$(GUIX) home -L . build config/home/ajbeckett.scm
