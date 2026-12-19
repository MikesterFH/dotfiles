#!/usr/bin/env bash
# Tests for nix/init/init.sh. Runs without Nix; with nix on PATH it also
# parses the generated files. Usage: bash nix/init/test.sh
set -uo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
init="$here/init.sh"
fails=0
t() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT

ids_personal=(--git-personal-name "Me" --git-personal-email "me@example.com" --git-work-name "Me W" --git-work-email "me@work.example")
ids_dev=(--git-work-name "Me W" --git-work-email "me@work.example" --git-client-name "Me C" --git-client-email "me@client.example")

for p in personal dev-server; do
  d="$tmp/$p"
  bash "$init" --platform home --profile "$p" --dir "$d" --source-dir /src/dotfiles "${ids_personal[@]}" </dev/null >"$tmp/$p.out" 2>&1
  t "$p: writes flake.nix, identity.nix, local.nix" '[ -f "$d/flake.nix" ] && [ -f "$d/identity.nix" ] && [ -f "$d/local.nix" ]'
  t "$p: identity has personal email" 'grep -q "me@example.com" "$d/identity.nix"'
  t "$p: identity has no client" '! grep -q client "$d/identity.nix"'
done

d="$tmp/dev"
bash "$init" --platform home --profile dev --dir "$d" --source-dir /src/dotfiles "${ids_dev[@]}" </dev/null >"$tmp/dev.out" 2>&1
t "dev: identity has client email" 'grep -q "me@client.example" "$d/identity.nix"'
t "dev: identity has no personal" '! grep -q personal "$d/identity.nix"'
t "dev: last line is the switch command with -b pre-nix" 'tail -1 "$tmp/dev.out" | grep -q -- "switch -b pre-nix --flake path:$d#default"'

bash "$init" --platform home --profile dev --dir "$tmp/noclient" --source-dir /src/dotfiles --git-work-name W --git-work-email w@x --git-client-name C </dev/null >"$tmp/nc.out" 2>&1
t "dev without client email fails naming the flag" '[ ! -e "$tmp/noclient/flake.nix" ] && grep -q -- "--git-client-email" "$tmp/nc.out"'

bash "$init" --platform home --profile bogus --dir "$tmp/bogus" "${ids_personal[@]}" </dev/null >"$tmp/bogus.out" 2>&1
t "unknown profile fails naming the allowed ones" 'grep -q "personal, dev, dev-server" "$tmp/bogus.out" && [ ! -e "$tmp/bogus" ]'

bash "$init" --platform home --profile personal --dir "$tmp/rel" --source-dir relative/path "${ids_personal[@]}" </dev/null >"$tmp/rel.out" 2>&1
t "relative source dir fails" 'grep -q -- "--source-dir" "$tmp/rel.out" && [ ! -e "$tmp/rel/flake.nix" ]'

# Re-running: refused without --force, local.nix survives --force
d="$tmp/personal"
echo '{ home = { programs.htop.enable = true; }; system = { }; }' >"$d/local.nix"
before="$(cat "$d/flake.nix" "$d/identity.nix")"
bash "$init" --platform home --profile personal --dir "$d" --source-dir /src/dotfiles "${ids_personal[@]}" </dev/null >"$tmp/again.out" 2>&1
rc=$?
t "second run without --force fails" '[ $rc -ne 0 ] && grep -q -- "--force" "$tmp/again.out"'
t "second run leaves files untouched" '[ "$before" = "$(cat "$d/flake.nix" "$d/identity.nix")" ]'
bash "$init" --platform home --profile dev-server --dir "$d" --source-dir /src/dotfiles "${ids_personal[@]}" --force </dev/null >"$tmp/force.out" 2>&1
t "--force rewrites identity" 'grep -q "\"dev-server\"" "$d/identity.nix"'
t "--force keeps a modified local.nix" 'grep -q htop "$d/local.nix"'

# Nix string escaping
d="$tmp/esc"
bash "$init" --platform home --profile personal --dir "$d" --source-dir /src/dotfiles \
  --git-personal-name 'A "quoted" ${x} \ name' --git-personal-email a@b --git-work-name W --git-work-email w@x </dev/null >/dev/null 2>&1
t "names are escaped for Nix" 'grep -qF '"'"'A \"quoted\" \${x} \\ name'"'"' "$d/identity.nix"'

# NixOS-WSL: system layer, cert and proxy in local.nix
d="$tmp/wsl"
echo "-----BEGIN CERTIFICATE-----" >"$tmp/corp.pem"
bash "$init" --platform wsl --profile dev --dir "$d" --source-dir /src/dotfiles "${ids_dev[@]}" \
  --ca-cert "$tmp/corp.pem" --proxy http://proxy.corp:3128 </dev/null >"$tmp/wsl.out" 2>&1
t "wsl: flake has nixosConfigurations.wsl" 'grep -q "nixosConfigurations.wsl" "$d/flake.nix"'
t "wsl: cert copied next to the flake" 'cmp -s "$tmp/corp.pem" "$d/ca.pem"'
t "wsl: local.nix carries cert and proxy" 'grep -q "./ca.pem" "$d/local.nix" && grep -q "http://proxy.corp:3128" "$d/local.nix"'
t "wsl: system switch is printed before the home switch" 'grep -n "nixos-rebuild switch" "$tmp/wsl.out" | cut -d: -f1 | { read a; b=$(grep -n "home-manager" "$tmp/wsl.out" | tail -1 | cut -d: -f1); [ "$a" -lt "$b" ]; }'
bash "$init" --platform home --profile dev --dir "$tmp/homecert" --source-dir /src/dotfiles "${ids_dev[@]}" --ca-cert "$tmp/corp.pem" </dev/null >"$tmp/hc.out" 2>&1
t "--ca-cert outside NixOS-WSL fails" '[ ! -e "$tmp/homecert/flake.nix" ] && grep -q "NixOS-WSL" "$tmp/hc.out"'

# macOS: nix-darwin + home-manager in one flake
d="$tmp/darwin"
bash "$init" --platform darwin --profile personal --dir "$d" --source-dir /src/dotfiles "${ids_personal[@]}" </dev/null >"$tmp/darwin.out" 2>&1
t "darwin: flake has darwinConfigurations.default" 'grep -q "darwinConfigurations.default" "$d/flake.nix"'
t "darwin: system is a darwin platform" 'grep -q -- "-darwin\"" "$d/identity.nix"'
t "darwin: last line is darwin-rebuild switch" 'tail -1 "$tmp/darwin.out" | grep -q "sudo darwin-rebuild switch --flake path:$d#default"'

# --force with an existing local.nix: cert still copied, user told to wire it in
d="$tmp/wsl"
rm -f "$d/ca.pem"
bash "$init" --platform wsl --profile dev --dir "$d" --source-dir /src/dotfiles "${ids_dev[@]}" \
  --ca-cert "$tmp/corp.pem" --force </dev/null >"$tmp/wslforce.out" 2>&1
t "wsl --force: cert copied even though local.nix exists" 'cmp -s "$tmp/corp.pem" "$d/ca.pem"'
t "wsl --force: warns that local.nix is kept" 'grep -q "local.nix" "$tmp/wslforce.out" && grep -q "certificateFiles" "$tmp/wslforce.out"'
t "wsl: GUI Applications off (they run on the Windows host)" 'grep -q "gui = false" "$d/flake.nix"'

t "wsl: git credentials from the Windows host" 'grep -q "wsl = true" "$d/flake.nix"'
WSL_DISTRO_NAME=Ubuntu bash "$init" --platform home --profile dev --dir "$tmp/ubuntu" --source-dir /src/dotfiles "${ids_dev[@]}" </dev/null >/dev/null 2>&1
t "home on a WSL distro: identity says wsl" 'grep -q "wsl *= true" "$tmp/ubuntu/identity.nix"'
WSL_DISTRO_NAME= bash "$init" --platform home --profile dev --dir "$tmp/plain" --source-dir /src/dotfiles "${ids_dev[@]}" </dev/null >/dev/null 2>&1
t "home elsewhere: identity says not wsl" 'grep -q "wsl *= false" "$tmp/plain/identity.nix"'

# NixOS-WSL keeps the running system's stateVersion
mkdir -p "$tmp/bin"; printf '#!/bin/sh\necho "24.11.20250101.abcdef (Vicuna)"\n' >"$tmp/bin/nixos-version"; chmod +x "$tmp/bin/nixos-version"
PATH="$tmp/bin:$PATH" bash "$init" --platform wsl --profile dev --dir "$tmp/sv" --source-dir /src/dotfiles "${ids_dev[@]}" </dev/null >/dev/null 2>&1
t "wsl: stateVersion taken from nixos-version" 'grep -q "stateVersion *= *\"24.11\"" "$tmp/sv/identity.nix"'

printf '#!/bin/sh\nexit 1\n' >"$tmp/bin/nixos-version"
PATH="$tmp/bin:$PATH" bash "$init" --platform wsl --profile dev --dir "$tmp/sv2" --source-dir /src/dotfiles "${ids_dev[@]}" </dev/null >/dev/null 2>&1
t "wsl: failing nixos-version falls back to 26.05" 'grep -q "stateVersion *= *\"26.05\"" "$tmp/sv2/identity.nix" && [ -f "$tmp/sv2/local.nix" ]'

# darwin: the first switch must not silently uninstall Homebrew formulae
t "darwin: init warns about Homebrew before the switch" 'grep -qi "homebrew" "$tmp/darwin.out"'

# agentbox: optional, switched on through identity.nix
d="$tmp/ab"
bash "$init" --platform home --profile dev --dir "$d" --source-dir /src/dotfiles "${ids_dev[@]}" \
  --harness claude-code --harness copilot --default-harness claude-code --agentbox-backend bwrap </dev/null >"$tmp/ab.out" 2>&1
t "agentbox: identity lists harnesses and default" 'grep -q "harnesses *= \[ \"claude-code\" \"copilot\" \]" "$d/identity.nix" && grep -q "defaultHarness *= \"claude-code\"" "$d/identity.nix"'
t "agentbox: backend written" 'grep -q "defaultBackend *= \"bwrap\"" "$d/identity.nix"'
t "agentbox: prints the logins" 'grep -q "agentbox login anthropic" "$tmp/ab.out" && grep -q "agentbox login github-copilot" "$tmp/ab.out"'
t "no harness: agentbox = null" 'grep -q "agentbox *= null" "$tmp/dev/identity.nix"'
bash "$init" --platform home --profile dev --dir "$tmp/abx" --source-dir /src/dotfiles "${ids_dev[@]}" --harness cursor </dev/null >"$tmp/abx.out" 2>&1
t "agentbox: unknown harness fails naming the four" '[ ! -e "$tmp/abx/flake.nix" ] && grep -q "claude-code, pi, copilot, opencode" "$tmp/abx.out"'
bash "$init" --platform home --profile dev --dir "$tmp/abd" --source-dir /src/dotfiles "${ids_dev[@]}" --harness pi --default-harness copilot </dev/null >"$tmp/abd.out" 2>&1
t "agentbox: default must be one of the harnesses" '[ ! -e "$tmp/abd/flake.nix" ] && grep -q -- "--default-harness" "$tmp/abd.out"'
bash "$init" --platform darwin --profile personal --dir "$tmp/abm" --source-dir /src/dotfiles "${ids_personal[@]}" --harness claude-code </dev/null >"$tmp/abm.out" 2>&1
t "agentbox: macOS gets seatbelt" 'grep -q "defaultBackend *= \"seatbelt\"" "$tmp/abm/identity.nix"'
t "agentbox: darwin flake switches it on" 'grep -q "programs.agentbox" "$tmp/abm/flake.nix"'
bash "$init" --platform darwin --profile personal --dir "$tmp/abmb" --source-dir /src/dotfiles "${ids_personal[@]}" --harness pi --agentbox-backend bwrap </dev/null >"$tmp/abmb.out" 2>&1
t "agentbox: bwrap refused on macOS" '[ ! -e "$tmp/abmb/flake.nix" ] && grep -q seatbelt "$tmp/abmb.out"'
bash "$init" --platform home --profile dev --dir "$tmp/abls" --source-dir /src/dotfiles "${ids_dev[@]}" --harness pi --agentbox-backend seatbelt </dev/null >"$tmp/abls.out" 2>&1
t "agentbox: seatbelt refused on Linux" '[ ! -e "$tmp/abls/flake.nix" ] && grep -q "macOS only" "$tmp/abls.out"'

if command -v nix >/dev/null; then
  for f in personal/identity.nix dev/identity.nix esc/identity.nix wsl/local.nix wsl/flake.nix personal/flake.nix darwin/flake.nix ubuntu/identity.nix ab/flake.nix ab/identity.nix abm/flake.nix abm/identity.nix; do
    t "nix parses $f" 'nix-instantiate --parse "$tmp/$f" >/dev/null 2>&1'
  done
fi

[ "$fails" -eq 0 ] && echo "all init tests passed" || { echo "$fails init test(s) failed"; exit 1; }
