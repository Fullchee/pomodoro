# Build as yourself, then install as root (see README):
#   make all SIGN_IDENTITY="Pomodoro Local Signing"
#   sudo make install
SIGN_IDENTITY ?= -
APP := build/Pomodoro.app
BIN = $(shell swift build -c release --show-bin-path)
SIGN = codesign --force --options runtime --timestamp=none --sign "$(SIGN_IDENTITY)"

.PHONY: all app helpers build test check install uninstall clean

all: app helpers

app: build
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp "$(BIN)/Pomodoro" $(APP)/Contents/MacOS/Pomodoro
	cp App/Info.plist $(APP)/Contents/Info.plist
	$(SIGN) $(APP)
	codesign --verify --strict $(APP)

helpers: build
	cp "$(BIN)/pomodorod" build/pomodorod
	cp "$(BIN)/pomo" build/pomo
	$(SIGN) --identifier local.pomodoro.daemon build/pomodorod
	$(SIGN) --identifier local.pomodoro.cli build/pomo

build:
	swift build -c release
	mkdir -p build

test:
	swift test

# Lints the install scripts and launchd plists without running them.
check:
	shellcheck scripts/*.sh
	plutil -lint launchd/*.plist App/Info.plist

# Copies build/ into place and loads the launchd jobs. Needs root; never builds, so .build stays yours.
install:
	scripts/install.sh

uninstall:
	scripts/uninstall.sh

clean:
	rm -rf build .build
