SHELL := /bin/bash
VERSION ?= 1.0.2
BUILD_NUMBER ?= 3

.PHONY: build test run app engine universal dmg clean release

build:
	swift build

test:
	swift test

run: build
	swift run iDrive

# Download the pinned rclone engine for the host architecture.
engine:
	bash scripts/fetch-rclone.sh

# Same, plus the other architecture, and lipo them into a universal binary.
universal: 
	bash scripts/fetch-rclone.sh universal

# App bundle for the host architecture -> dist/iDrive.app
app:
	VERSION=$(VERSION) BUILD_NUMBER=$(BUILD_NUMBER) bash scripts/build-app.sh

# Universal app bundle -> dist/iDrive.app
app-universal:
	VERSION=$(VERSION) BUILD_NUMBER=$(BUILD_NUMBER) bash scripts/build-app.sh --universal

# Compressed DMG from the existing dist/iDrive.app
dmg:
	VERSION=$(VERSION) bash scripts/make-dmg.sh

# One-shot local release: universal app + DMG
release: app-universal dmg
	@ls -lh dist/

clean:
	rm -rf .build dist Resources/AppIcon.icns
