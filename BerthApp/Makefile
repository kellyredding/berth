SCHEME         := Berth
DERIVED_DATA   := build
CONFIG_DEBUG   := Debug
CONFIG_RELEASE := Release

APP_NAME       := Berth
VERSION        := $(shell cat ../VERSION)
LSREGISTER     := /System/Library/Frameworks/CoreServices.framework/Versions/Current/Frameworks/LaunchServices.framework/Versions/Current/Support/lsregister

FIXTURE        := $(abspath ../fixtures/export.json)
ICON_SET       := BerthApp/Assets.xcassets/AppIcon.appiconset

# Xcode saves the environment it is given in its build folder, so ReleaseKit's
# clean-env leaves the shell's credentials out of it, and saved-env checks that
# the development build holds none.
XCODEBUILD     = ../vendor/ReleaseKit/bin/clean-env xcodebuild -project BerthApp.xcodeproj \
                   -derivedDataPath $(DERIVED_DATA) MARKETING_VERSION=$(VERSION)

.PHONY: all generate validate-js build smoke check release clean icon

all: build

generate:
	xcodegen generate

# JavaScript embedded in Swift literals marked `// js-validate` is opaque to
# xcodebuild, so a syntax error would compile clean and fail only in the page.
# Without node the build stops here rather than skipping the check.
validate-js:
	@command -v node >/dev/null || { echo "validate-js: node is not installed, and it checks the JavaScript embedded in the app; install it (brew install node) and build again" >&2; exit 1; }
	node scripts/validate-js.mjs

# Builds unregister their own product, which Xcode registers with Launch
# Services, so a development build never shadows an installed site app.
build: generate validate-js
	../vendor/ReleaseKit/test/saved-env $(DERIVED_DATA) -- $(XCODEBUILD) -scheme $(SCHEME) -configuration $(CONFIG_DEBUG) build
	@$(LSREGISTER) -u "$(CURDIR)/$(DERIVED_DATA)/Build/Products/$(CONFIG_DEBUG)/$(APP_NAME).app" 2>/dev/null || true

# A Codable type compiles whether or not its keys match the CLI's export, so
# the build proves nothing about decoding; this does.
smoke: generate
	$(XCODEBUILD) -scheme BerthSmoke -configuration $(CONFIG_DEBUG) build
	"$(DERIVED_DATA)/Build/Products/$(CONFIG_DEBUG)/BerthSmoke" "$(FIXTURE)"

check: build smoke

# The template `berth sites build --template` takes in development:
# build/Build/Products/Release/Berth.app. Universal, since a site app is a copy.
release: generate validate-js
	$(XCODEBUILD) -scheme $(SCHEME) -configuration $(CONFIG_RELEASE) \
	  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build
	@$(LSREGISTER) -u "$(CURDIR)/$(DERIVED_DATA)/Build/Products/$(CONFIG_RELEASE)/$(APP_NAME).app" 2>/dev/null || true

# Draws every size of the app icon from its geometry.
icon:
	swift Icon/berth-icon.swift "$(ICON_SET)"
	@echo "Drew $(ICON_SET)"

clean:
	rm -rf $(DERIVED_DATA)
