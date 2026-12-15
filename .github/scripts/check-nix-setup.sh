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
home=$(nix build --no-link --print-out-paths "${ov[@]}" "path:$d#homeConfigurations.default.activationPackage" 2>/dev/null)
gitcfg="$home/home-files/.config/git/config"
t "WSL home: git asks the Windows GCM through the wrapper in \$HOME (ADR 0029)" 'grep -qxF "	helper = $HOME/.config/git/credential-manager-wsl" "$gitcfg" && [ -x "$home/home-files/.config/git/credential-manager-wsl" ]'
t "WSL home: one credential per Azure DevOps organization" '[ "$(git config -f "$gitcfg" "credential.https://dev.azure.com.useHttpPath")" = true ]'
t "direnv loads dev shells with nix-direnv (ADR 0030)" '[ -x "$out/home-path/bin/direnv" ] && [ -e "$out/home-files/.config/direnv/lib/hm-nix-direnv.sh" ]'
shell=$(mktemp -d); repo=$PWD; (cd "$shell" && nix flake init -t "path:$repo" >/dev/null 2>&1)
t "dev shell template evaluates" '[ -f "$shell/.envrc" ] && nix eval --raw --override-input nixpkgs "path:$(nix eval --raw "${ov[@]}" ./nix/ci#nixosConfigurations.wsl.pkgs.path)" "path:$shell#devShells.x86_64-linux.default.drvPath" >/dev/null 2>&1'
t "README never switches the CI darwin consumer" '! grep -q "nix/darwin#MMBP" README.md'
exit $f
