# shellcheck shell=bash
# shellcheck disable=SC2034 # read by ReleaseKit's cores, sourced after this
# Berth's signing settings for ReleaseKit's cores: where the release identity
# lives in 1Password, and the names signing goes by. The pin is the certificate
# install.app.sh names. Sourced by app.sh, for a release, and by sign-app.sh,
# for site apps, which every install holds beside this. Two variables name the
# identity, set in the signer's own shell profile, never in this repository,
# and neither has a default:
#
#   BERTH_SIGNING_OP_ACCOUNT  the 1Password account holding the identity: its
#                             sign-in address or account ID (op --account)
#   BERTH_SIGNING_OP_ITEM     the identity's item, op://VAULT/ITEM, as
#                             bin/signing-identity create stores it
#
# A signer with a key source exports RK_KEY_SOURCE_PATH in their own profile;
# Berth names none.

RK_BINARY_ID_PREFIX="com.kellyredding.berth"
RK_SIGNING_OP_ACCOUNT_VAR=BERTH_SIGNING_OP_ACCOUNT
RK_SIGNING_OP_ITEM_VAR=BERTH_SIGNING_OP_ITEM
# The signing's name, as a key source knows it.
RK_SIGNING_NAME="berth-macos-release"
