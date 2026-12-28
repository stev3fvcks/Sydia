# Sydia — developer tasks
#
# Requirements: Xcode 16+, XcodeGen (`brew install xcodegen`), Python 3 with
# Pillow only for regenerating the app icon.

.PHONY: project build test-core test icon clean probe

project:
	xcodegen generate

build: project
	xcodebuild -project Sydia.xcodeproj -scheme Sydia \
		-destination 'generic/platform=iOS Simulator' \
		-derivedDataPath build/DerivedData build CODE_SIGNING_ALLOWED=NO

test-core:
	swift test --package-path Packages/SydiaCore

test: test-core

icon:
	python3 scripts/make-icon.py

probe:
	swift run --package-path Packages/SydiaCore sydia-probe https://repo.chariz.com/

clean:
	rm -rf build Packages/SydiaCore/.build Sydia.xcodeproj
