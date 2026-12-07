APP     := neiro.app
PREFIX  ?= /Applications
BINDIR  ?= /usr/local/bin
BIN     := $(PREFIX)/$(APP)/Contents/MacOS/neiro

.PHONY: build install link uninstall clean

# Release build into ./build/Release/neiro.app
build:
	xcodebuild -project Neiro.xcodeproj -target neiro -configuration Release SYMROOT="$(CURDIR)/build" -quiet

# Copy to /Applications and register it to run at login (restarts it if already running).
install: build
	rm -rf "$(PREFIX)/$(APP)"
	cp -R "build/Release/$(APP)" "$(PREFIX)/"
	"$(BIN)" install

# Put the `neiro` command on your PATH (may need sudo for /usr/local/bin).
link:
	mkdir -p "$(BINDIR)"
	ln -sf "$(BIN)" "$(BINDIR)/neiro"

uninstall:
	-"$(BIN)" uninstall
	rm -rf "$(PREFIX)/$(APP)"
	if [ -L "$(BINDIR)/neiro" ]; then rm -f "$(BINDIR)/neiro"; fi

clean:
	rm -rf build
