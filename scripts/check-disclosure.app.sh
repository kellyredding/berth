# shellcheck shell=bash
# Berth's half of scripts/check-disclosure.sh: what is private here, and what
# only looks it. CLAUDE.md, "This repository is public", has the rule.

# shellcheck disable=SC2034 # read by ReleaseKit's disclosure-core.sh
RK_PRIVATE_LISTS=(
  "denylisted term|BERTH_DENYLIST|~/.berth/denylist.txt|patterns|any-case"
)

rk_disclosure_kinds() {
  rk_disclosure_emails "email address not on example.com, .org or .net" \
    '(?i)[^@]*@([a-z0-9-]+\.)*example\.(com|org|net)'

  # Work and Personal are the generic vaults the specs invent, one starting with
  # [ or ( is a regular expression, and ReleaseKit's scripts fill the variables.
  rk_disclosure_references "1Password reference to a vault that is not a placeholder" \
    '[A-Z]+' '<[^>]*>' '…' 'Vault' 'Example[^/]*' 'Work' 'Personal' '[\[(].*' \
    '[$](rkkn_vault_id|rkkn_vault_name|rksi_vault)'

  # Even the common address that starts with my names an account.
  rk_disclosure_kind "1Password account address that is not a placeholder" "" \
    '(<[^>[:space:]]*>|[a-z0-9][a-z0-9_-]*)\.1passw[o]rd\.(com|eu|ca)' \
    '(?i)(example|<[^>]*>)\.1password\.(com|eu|ca)'

  # One with no digit, or no letter, is a word or a number. The last two are
  # pieces of a small base64 program in ReleaseKit's tests.
  rk_disclosure_kind "26-character 1Password-style ID" "" '\b[a-z0-9]{26}\b' \
    '[A-Za-z]+' '[0-9]+' '[a]gIqPP72ciiDIufa8k2Vtaklxs' '[3]5ps3VFspWUdm8P1VtdHx7JFe0'

  rk_disclosure_homes "personal path under /Users or /home" 'me|you|someone|Shared'

  # Berth's own bundle identifiers have the shape of a host.
  rk_disclosure_kind "host on a real domain in a fixture or the starter config" \
    'fixtures/|config/starter\.json' \
    '(://|")(\*\.)?([a-z0-9-]+\.)+[a-z][a-z0-9-]*' \
    '(?i)(://|")(\*\.)?([a-z0-9-]+\.)*(example\.(com|org|net)|[a-z0-9-]+\.(test|example|invalid|localhost))' \
    '(?i)"example\.1password\.com' \
    '"com\.kellyredding\.berth(\.[a-z0-9-]+)?'
}

rk_disclosure_advice() {
  cat <<'EOF'

This repository is public. Anything about a particular person or account
belongs in their own config and environment, not here.

A denylisted term: take it out, and never add it to any file in this
repository. Only an "allowed:" line in the private list itself excuses one.

Any other find goes by its shape alone. If it is a false positive, add a narrow
allowance to scripts/check-disclosure.app.sh, run vendor/ReleaseKit/bin/assemble,
and say in the commit why it is safe.
EOF
}
