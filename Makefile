# Install:  sudo make install   (then: sudo gpu-mode setup)
# An existing /etc/gpu-power-profiles.conf is kept.
# Packages: make install DESTDIR=... PREFIX=/usr
PREFIX  ?= /usr
DESTDIR ?=
UUID    := gpu-power-profiles@aiviera.github.io
VERSION := 1.0.0

BIN  := $(DESTDIR)$(PREFIX)/bin
LIB  := $(DESTDIR)$(PREFIX)/lib
SHR  := $(DESTDIR)$(PREFIX)/share

.PHONY: install uninstall lint dist

install:
	install -Dm755 src/gpu-mode $(BIN)/gpu-mode
	install -Dm755 src/gpu-run  $(BIN)/gpu-run
	install -Dm644 data/gpu-power-profiles@.service $(LIB)/systemd/system/gpu-power-profiles@.service
	install -Dm644 data/90-gpu-power-profiles.conf  $(LIB)/environment.d/90-gpu-power-profiles.conf
	[ -e $(DESTDIR)/etc/gpu-power-profiles.conf ] || \
	    install -Dm644 data/gpu-power-profiles.conf $(DESTDIR)/etc/gpu-power-profiles.conf
	install -Dm644 -t $(SHR)/gnome-shell/extensions/$(UUID) extension/$(UUID)/*

uninstall:
	rm -f  $(BIN)/gpu-mode $(BIN)/gpu-run \
	       $(LIB)/systemd/system/gpu-power-profiles@.service \
	       $(LIB)/environment.d/90-gpu-power-profiles.conf
	rm -rf $(SHR)/gnome-shell/extensions/$(UUID)

lint:
	shellcheck -x src/gpu-mode src/gpu-run install.sh

dist:
	git archive --prefix=gpu-power-profiles-$(VERSION)/ -o gpu-power-profiles-$(VERSION).tar.gz HEAD
