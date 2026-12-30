.PHONY: all audit hooks check build dev test lint format clean \
        cli-build cli-check cli-dev cli-test cli-lint cli-format cli-clean \
        app-check app-release wiring-check

# ReleaseKit's test marker, for every target: an install a test reaches goes
# only into a sandboxed HOME, or is refused.
export RK_SANDBOX := 1

all: cli-build

# --- Disclosure audit ---

# Refuses personal details in every file git doesn't ignore. Part of `check`
# rather than an optional extra: a leak cannot be undone by a later commit, so
# the only useful time to catch one is before it is committed.
audit:
	./scripts/check-disclosure.sh

# --- Commit hooks ---

hooks:
	git config core.hooksPath .githooks

# --- Crystal CLI ---

cli-build:   ; $(MAKE) -C tools/berth build
cli-check:   ; $(MAKE) -C tools/berth check
cli-dev:     ; $(MAKE) -C tools/berth dev
cli-test:    ; $(MAKE) -C tools/berth test
cli-lint:    ; $(MAKE) -C tools/berth lint
cli-format:  ; $(MAKE) -C tools/berth format
cli-clean:   ; $(MAKE) -C tools/berth clean

# --- Swift app ---

# The template, for a release. bin/package runs it beside cli-build.
app-release: ; $(MAKE) -C BerthApp release

# A release gate: its last line records it for a release of this same tree.
app-check:
	$(MAKE) -C BerthApp check
	@$(RK_GATE_PASSED)

# --- ReleaseKit ---

# releasekit-check, install-test, forwarder-test and full-check, as in every app.
include vendor/ReleaseKit/releasekit.mk
RK_INSTALL_TEST_ARGS = --expect .berth/bin/berth --expect .berth/template/Berth.app \
  --expect .berth/libexec/bin/lib/sign-app.sh --expect .berth/installed-manifest.json \
  --version-cmd .local/bin/berth --helper .berth/bin/releasekit-update \
  --retired .berth/libexec/sign-app.sh \
  --keep .berth/config.json --keep .berth/denylist.txt --keep .berth/runtime/logs/mail.log \
  --keep Applications/Mail.app/Contents/Info.plist
RK_FORWARDER_TEST_ARGS = --app Berth --doctor tools/berth/build/berth
RK_FULL_CHECK_UNIT = check
RK_FULL_CHECK_APP = app-check
RK_FULL_CHECK_INSTALL = install-test
# Set outside, SPEC_SPLIT can cut the CLI's specs to one slice, and
# RK_CLEAN_KEEP widens what the app's builds are given.
RK_GATE_VARIABLES = SPEC_SPLIT RK_CLEAN_KEEP

# bin/package and bin/release source this copy's cores, name no key or approval
# source of Berth's own, and a release is approved by Berth's name alone.
wiring-check:
	env -u RK_KEY_SOURCE_PATH -u RK_APPROVAL_SOURCE_PATH vendor/ReleaseKit/scripts/wiring-check --sandbox \
	    --key-source none --approval-source none --names "Berth, berth" --other-apps "" \
	    --approves "release Berth" --refuses "release it now"

# --- Aggregates ---

build: cli-build
clean: cli-clean

# `check` is the audit, ReleaseKit's checks and the CLI's, and `app-check` the
# app's; a change touching both sides needs both. forwarder-test runs the dev
# binary cli-check builds, so it comes after. A release gate, as app-check is.
check: audit
	@env -u MAKEFLAGS -u MFLAGS vendor/ReleaseKit/bin/keychain-list-guard \
	    vendor/ReleaseKit/bin/side-by-side releasekit-check wiring-check cli-check
	@$(MAKE) --no-print-directory forwarder-test
	@$(RK_GATE_PASSED)
dev:    cli-dev
test:   cli-test
lint:   cli-lint
format: cli-format
