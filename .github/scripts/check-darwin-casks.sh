#!/usr/bin/env bash
# The MMBP's Homebrew casks (nix/darwin/homebrew.nix) must be exactly the
# personal Profile's `brew = "cask:…"` Applications from applications.toml.
# Usage: check-darwin-casks.sh <repo>
set -euo pipefail
repo="$1"
want="$(python3 - "$repo/home/.chezmoidata/applications.toml" <<'PY'
import sys, tomllib
apps = tomllib.load(open(sys.argv[1], "rb"))["application"]
print("\n".join(sorted(a["brew"][5:] for a in apps
      if "personal" in a["profiles"] and a.get("brew", "").startswith("cask:"))))
PY
)"
got="$(nix eval --json --override-input dotfiles "path:$repo" \
  "path:$repo/nix/darwin#darwinConfigurations.MMBP.config.homebrew.casks" \
  --apply 'cs: map (c: c.name) cs' | python3 -c 'import json,sys; print("\n".join(sorted(json.load(sys.stdin))))')"
if [ "$want" = "$got" ]; then echo "ok casks match applications.toml"; else
  diff <(echo "$want") <(echo "$got"); echo "FAIL casks differ"; exit 1; fi
