# shellcheck shell=bash
# shellcheck disable=SC2034 # read by ReleaseKit's cores, sourced after this
# Berth's names for ReleaseKit's cores (vendor/ReleaseKit/scripts), with its
# signing settings. Sourced by bin/package, bin/release and
# bin/signing-identity; each defines its own hooks. The names the installer
# shares, the pin among them, are install.app.sh's, where the cores read them.

# shellcheck source-path=SCRIPTDIR source=signing.sh
. "$(dirname "${BASH_SOURCE[0]}")/signing.sh"

# What the 1Password prompt and a key source's approval call it.
RK_SIGNING_LABEL="Berth.app"
RK_SIGNING_PROGRESS_LABEL="Berth.app and berth"
# Runs on macOS 15, but builds only on 26, the machine that builds a release.
RK_BUILD_MIN_MACOS=26
# Laid out as in a checkout. Never at libexec/sign-app.sh: an install.sh from
# before ReleaseKit would take the archive and leave out its update helper.
RK_STAGED_PATHS="bin/lib/sign-app.sh=libexec/bin/lib/sign-app.sh bin/lib/signing.sh=libexec/bin/lib/signing.sh
  install.app.sh=libexec/install.app.sh releasekit.conf=libexec/releasekit.conf
  certificates=libexec/certificates vendor/ReleaseKit/scripts=libexec/vendor/ReleaseKit/scripts"
# What berth update's help says an update replaces.
RK_UPDATE_INSTALLS=$'Updates berth, the template and the signing script in ~/.berth, never your\nconfig, then rebuilds every site app from the new template and signs it.'
