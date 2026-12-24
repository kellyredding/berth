#!/usr/bin/env bash
# Signs site apps for `berth sites build`, over ReleaseKit's sign.sh: every
# bundle in one signing, so the release identity costs one approval however
# many there are.
#
# Usage: sign-app.sh (op|adhoc) <bundle.app>...
#
# op:    the release identity, held to the certificate Berth pins, from
#        1Password or the signer's key source. signing.sh, beside this, has the
#        two variables it needs; it exits 2 when either is unset.
# adhoc: no identity. macOS treats every ad hoc build as a new app, so an
#        installed site app may lose its notification permission and login
#        item. Development only; never for anything installed.
set -euo pipefail

# The checkout, or the libexec folder an install lays out like one.
RK_ROOT="$(cd "$(dirname "$0")/../.." && pwd)"

# shellcheck source-path=SCRIPTDIR source=signing.sh
. "$RK_ROOT/bin/lib/signing.sh"
# What the 1Password prompt and a key source's approval call it.
# shellcheck disable=SC2034 # read by ReleaseKit's sign.sh
RK_SIGNING_LABEL="Berth's site apps"
# shellcheck source-path=SCRIPTDIR source=../../vendor/ReleaseKit/scripts/sign.sh
. "$RK_ROOT/vendor/ReleaseKit/scripts/sign.sh"
rk_sign "$@"
