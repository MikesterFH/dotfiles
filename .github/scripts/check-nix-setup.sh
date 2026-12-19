#!/usr/bin/env bash
# Regression checks for the Nix path that the asserts and init tests do not
# cover (ADR 0028). Usage: check-nix-setup.sh  (from anywhere in the clone)
set -uo pipefail
cd "$(git rev-parse --show-toplevel)"
f=0; t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; f=1; fi; }
ov=(--override-input dotfiles "path:$PWD")
t "darwin Homebrew cleanup stays none until the chezmoi path is gone" '[ "$(nix eval --raw "${ov[@]}" "path:$PWD/nix/darwin#darwinConfigurations.MMBP.config.homebrew.onActivation.cleanup" 2>/dev/null)" = none ]'
out=$(nix build --no-link --print-out-paths "${ov[@]}" ./nix/ci#homeConfigurations.dev.activationPackage 2>/dev/null)
t "activation checks dotfiles.sourceDir" 'grep -q "dotfiles.sourceDir" "$out/activate"'
d=$(mktemp -d)/df
nix run "path:$PWD#init" -- --platform wsl --profile dev --dir "$d" --source-dir /src/dotfiles --git-work-name W --git-work-email w@x --git-client-name C --git-client-email c@x >/dev/null 2>&1
t "WSL home installs no GUI apps" '! nix eval --json "${ov[@]}" "path:$d#homeConfigurations.default.config.home.packages" --apply "ps: map (p: p.pname or p.name) ps" 2>/dev/null | grep -q vscode'
t "README never switches the CI darwin consumer" '! grep -q "nix/darwin#MMBP" README.md'
exit $f
