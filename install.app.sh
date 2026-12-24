# shellcheck shell=bash
# shellcheck disable=SC2034 # read by ReleaseKit's install-core.sh and cores
# Berth's names and hooks for ReleaseKit's installer: vendor/ReleaseKit/bin/assemble
# writes install.sh from this file and install-core.sh. ReleaseKit's cores read
# the names it shares from here too, so the packaging and the release agree.

RK_TOOL="berth"
RK_DISPLAY_NAME="Berth"
RK_REPO="kellyredding/berth"
RK_ASSET="berth-darwin.tar.gz"
RK_ROOT_DIR="$HOME/.berth"
RK_MIN_MACOS=15
RK_ARCHS="arm64 x86_64"
RK_HELPERS="releasekit-update"
# The template every site app is copied from, never one of the person's apps.
RK_APPS_DIR="$RK_ROOT_DIR/template"
RK_LAUNCH_SERVICES=true
RK_OPEN_COMMAND="berth open SITE"
# sign-app.sh, which `berth sites build` signs site apps with, and what it reads.
RK_INSTALLED_PATHS="libexec"
RK_CERTIFICATE="certificates/release.der"
RK_IDENTITY="Berth Release Signing"
# The CLI reads its root from BERTH_ROOT, which the specs point at a sandbox.
RK_ROOT_VAR="BERTH_ROOT"

# `berth update` rebuilds the site apps itself, and says so.
# shellcheck disable=SC2329 # ReleaseKit's hook, called by install-core.sh
rk_next_step() {
  [[ -z "${BERTH_INSTALL_FROM_UPDATE:-}" ]] || return 0
  rk_say "Build your site apps from the new template with: berth sites build --all"
  rk_say "It signs them with the identity BERTH_SIGNING_OP_ACCOUNT and BERTH_SIGNING_OP_ITEM name,"
  rk_say "set in your shell profile. Running site apps keep their old build until you restart them."
}
