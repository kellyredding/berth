.PHONY: build clean test lint format check dev

# A cache per checkout, so two spec runs at once can't swap spec programs.
export CRYSTAL_CACHE_DIR ?= $(CURDIR)/build/crystal-cache

BUILDDIR := build
SPEC_PROCESSES ?= 4

# ReleaseKit's test marker: the specs point BERTH_ROOT at a sandbox but keep
# HOME, so an install a spec reaches is refused rather than made in it.
export RK_SANDBOX = 1

# The linker takes the binary's minimum macOS from this. Unset, it is the
# building Mac's own version, and older Macs refuse to start the CLI.
# bin/package sets it from RK_MIN_MACOS for every build it runs, and that wins.
export MACOSX_DEPLOYMENT_TARGET ?= 15.0

# Builds the dev binary beside the specs: the integration specs run it.
test:
	../../vendor/ReleaseKit/bin/spec-split --processes $(SPEC_PROCESSES) --beside dev --tmpdir /tmp

lint:
	crystal tool format --check src spec

format:
	crystal tool format src spec

check: lint test

dev:
	@mkdir -p $(BUILDDIR)
	crystal build -o $(BUILDDIR)/berth src/berth.cr

# Universal: Apple Silicon natively, then Intel cross-compiled. Crystal only
# compiles the Intel object and prints the link command, so it is run with
# `-arch x86_64` added; Crystal's bundled static libraries hold both.
build:
	@mkdir -p $(BUILDDIR)
	crystal build --release --no-debug -o $(BUILDDIR)/berth-arm64 src/berth.cr
	crystal build --release --no-debug --cross-compile --target x86_64-apple-macosx$(MACOSX_DEPLOYMENT_TARGET) \
	  -o $(BUILDDIR)/berth-x86_64 src/berth.cr > $(BUILDDIR)/link-x86_64.sh
	sh -c "$$(sed 's/^cc /cc -arch x86_64 /' $(BUILDDIR)/link-x86_64.sh)"
	lipo -create -output $(BUILDDIR)/berth $(BUILDDIR)/berth-arm64 $(BUILDDIR)/berth-x86_64

clean:
	rm -rf $(BUILDDIR) lib .shards
