# Builds build/Pomodoro.app. Sign with a stable identity for daily use (see README):
#   make app SIGN_IDENTITY="Pomodoro Local Signing"
SIGN_IDENTITY ?= -
APP := build/Pomodoro.app

.PHONY: app build test clean

app: build
	rm -rf $(APP)
	mkdir -p $(APP)/Contents/MacOS
	cp "$$(swift build -c release --show-bin-path)/Pomodoro" $(APP)/Contents/MacOS/Pomodoro
	cp App/Info.plist $(APP)/Contents/Info.plist
	codesign --force --options runtime --timestamp=none --sign "$(SIGN_IDENTITY)" $(APP)
	codesign --verify --strict $(APP)

build:
	swift build -c release --product Pomodoro

test:
	swift test

clean:
	rm -rf build .build
