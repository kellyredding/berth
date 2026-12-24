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
# The template every site app is copied from, never one of the person's apps, so
# never registered with Launch Services either (rk_before_record, below).
RK_APPS_DIR="$RK_ROOT_DIR/template"
RK_LAUNCH_SERVICES=false
RK_OPEN_COMMAND="berth open SITE"
# sign-app.sh, which `berth sites build` signs site apps with, and what it reads.
RK_INSTALLED_PATHS="libexec"
RK_CERTIFICATE="certificates/release.der"
RK_IDENTITY="Berth Release Signing"
# The CLI reads its root from BERTH_ROOT, which the specs point at a sandbox.
RK_ROOT_VAR="BERTH_ROOT"

# The template is not an app anyone opens, and must never be offered a link:
# undoes a registration something else made, of it or of anything staged beside
# it. A sandbox's install (RK_REGISTER false) reads and changes none.
# shellcheck disable=SC2329 # ReleaseKit's hook, called by install-core.sh
rk_before_record() {
  $RK_REGISTER || return 0
  local lsregister dump path
  # Not on PATH but in a test's sandbox, whose stand-in is used.
  lsregister="$(command -v lsregister || true)"
  lsregister="${lsregister:-/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister}"
  if ! dump="$("$lsregister" -dump </dev/null 2>/dev/null)"; then
    rk_step "Could not read Launch Services' registrations; run berth doctor to check the template is not registered"
    return 0
  fi
  while IFS= read -r path; do
    [[ "$path" == "$RK_APPS_DIR"/* ]] || continue
    if "$lsregister" -u "$path" </dev/null >/dev/null 2>&1; then
      rk_step "Unregistered $path from Launch Services"
    else
      rk_step "Could not unregister $path from Launch Services; run lsregister -u on it"
    fi
  done < <(printf '%s\n' "$dump" | sed -n 's/^path: *\(.*\) (0x[0-9a-f]*)$/\1/p' | sort -u)
}

# `berth update` rebuilds the site apps itself, and says so.
# shellcheck disable=SC2329 # ReleaseKit's hook, called by install-core.sh
rk_next_step() {
  [[ -z "${BERTH_INSTALL_FROM_UPDATE:-}" ]] || return 0
  rk_say "Build your site apps from the new template with: berth sites build --all"
  rk_say "It signs them with the identity BERTH_SIGNING_OP_ACCOUNT and BERTH_SIGNING_OP_ITEM name,"
  rk_say "set in your shell profile. Running site apps keep their old build until you restart them."
}
