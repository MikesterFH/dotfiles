#!/usr/bin/env bash
# Sets up a machine for these dotfiles the Nix way: asks what `chezmoi init`
# asked (Profile, git identities) and writes a private local flake that
# consumes this repo. Nothing it writes is ever committed.
# docs/superpowers/specs/2026-12-03-nix-everywhere-design.md
set -euo pipefail

templates="${DOTFILES_INIT_TEMPLATES:-$(cd "$(dirname "$0")" && pwd)/templates}"
dir="$HOME/.config/dotfiles" source_dir="" profile="" platform="" ca_cert="" proxy="" force=0
declare -A git=()

die() { echo "init: $*" >&2; exit 1; }
usage() {
  cat <<USAGE
usage: init [--profile personal|dev|dev-server] [--git-<id>-name N --git-<id>-email E]...
            [--source-dir DIR] [--ca-cert FILE] [--proxy URL] [--dir DIR] [--force]
<id> is personal, work or client. Missing values are asked for on a terminal.
USAGE
}

while [ $# -gt 0 ]; do
  case "$1" in
    --profile)    profile="$2"; shift 2 ;;
    --git-*-name|--git-*-email)
      key="${1#--git-}"; git["${key%-*}.${key##*-}"]="$2"; shift 2 ;;
    --source-dir) source_dir="$2"; shift 2 ;;
    --ca-cert)    ca_cert="$2"; shift 2 ;;
    --proxy)      proxy="$2"; shift 2 ;;
    --dir)        dir="$2"; shift 2 ;;
    --platform)   platform="$2"; shift 2 ;;  # home | wsl | darwin; detected when absent
    --force)      force=1; shift ;;
    -h|--help)    usage; exit 0 ;;
    *)            usage >&2; die "unknown argument: $1" ;;
  esac
done

# ask VAR FLAG PROMPT [DEFAULT]: keep a given value, else prompt on a tty, else fail.
ask() {
  local var="$1" flag="$2" prompt="$3" def="${4:-}" val
  [ -n "${!var}" ] && return
  if [ -t 0 ]; then
    read -r -p "$prompt${def:+ [$def]}: " val
    printf -v "$var" '%s' "${val:-$def}"
  else
    printf -v "$var" '%s' "$def"
  fi
  [ -n "${!var}" ] || die "missing $flag"
}

if [ -z "$platform" ]; then
  case "$(uname -s)" in
    Darwin) platform=darwin ;;
    *) if [ -e /etc/NIXOS ] && [ -n "${WSL_DISTRO_NAME:-}" ]; then platform=wsl; else platform=home; fi ;;
  esac
fi
[ "$platform" = wsl ] || [ -z "$ca_cert$proxy" ] || die "--ca-cert and --proxy only apply on NixOS-WSL"
[ -z "$ca_cert" ] || [ -r "$ca_cert" ] || die "--ca-cert: cannot read $ca_cert"

ask profile --profile "Profile (personal, dev, dev-server)"
case "$profile" in personal|dev|dev-server) ;; *) die "unknown profile '$profile', allowed: personal, dev, dev-server" ;; esac
# ADR 0004: dev → work+client, else personal+work
if [ "$profile" = dev ]; then ids=(work client); else ids=(personal work); fi
for id in "${ids[@]}"; do
  for f in name email; do
    v="${git[$id.$f]:-}"
    ask v "--git-$id-$f" "git $id $f"
    git[$id.$f]="$v"
  done
done
ask source_dir --source-dir "Clone of the dotfiles" "$HOME/dotfiles"
case "$source_dir" in /*) ;; *) die "--source-dir must be absolute, got '$source_dir'" ;; esac

if [ -e "$dir/flake.nix" ] && [ "$force" -ne 1 ]; then
  die "$dir already set up; rerun with --force to rewrite flake.nix and identity.nix (local.nix is kept)"
fi

# Nix string literal: escape \, " and ${
nixstr() { local s="${1//\\/\\\\}"; s="${s//\"/\\\"}"; s="${s//\$\{/\\\$\{}"; printf '"%s"' "$s"; }

mkdir -p "$dir"
cp "$templates/$platform.nix" "$dir/flake.nix"
chmod u+w "$dir/flake.nix"
{
  echo "# Written by init; rerun it with --force to change these answers."
  echo "{"
  echo "  system        = $(nixstr "$(uname -m | sed 's/arm64/aarch64/')-$([ "$platform" = darwin ] && echo darwin || echo linux)");"
  echo "  username      = $(nixstr "$(id -un)");"
  echo "  homeDirectory = $(nixstr "$HOME");"
  echo "  profile       = $(nixstr "$profile");"
  echo "  sourceDir     = $(nixstr "$source_dir");"
  # NixOS-WSL: keep the release the distro was installed with.
  if [ "$platform" = wsl ]; then
    sv="$( (nixos-version 2>/dev/null || true) | cut -c1-5)"
    echo "  stateVersion  = $(nixstr "${sv:-26.05}");"
  fi
  echo "  git = {"
  for id in "${ids[@]}"; do
    echo "    $id = { name = $(nixstr "${git[$id.name]}"); email = $(nixstr "${git[$id.email]}"); };"
  done
  echo "  };"
  echo "}"
} >"$dir/identity.nix"

[ -z "$ca_cert" ] || cp "$ca_cert" "$dir/ca.pem"
if [ -e "$dir/local.nix" ]; then
  [ -z "$ca_cert$proxy" ] || echo "local.nix is kept as it is: add security.pki.certificateFiles = [ ./ca.pem ]; and networking.proxy.default there yourself."
else
  {
    echo "# Your additions: home-manager options under home, NixOS options under system."
    echo "{"
    echo "  home = { };"
    echo "  system = {"
    [ -z "$ca_cert" ] || echo "    security.pki.certificateFiles = [ ./ca.pem ];"
    [ -z "$proxy" ]   || echo "    networking.proxy.default = $(nixstr "$proxy");"
    echo "  };"
    echo "}"
  } >"$dir/local.nix"
fi

[ -d "$source_dir" ] || echo "Clone the dotfiles first: git clone https://github.com/MikesterFH/dotfiles $source_dir"
[ "$platform" = darwin ] && echo "Homebrew: undeclared casks and formulae are kept (cleanup = none); the GUI apps become declared casks. Run 'brew bundle dump' first if you want a record."
echo "Then run:"
case "$platform" in
  darwin) echo "  sudo darwin-rebuild switch --flake path:$dir#default" ;;
  wsl)    echo "  sudo nixos-rebuild switch --flake path:$dir#wsl"
          echo "  nix run github:nix-community/home-manager -- switch -b pre-nix --flake path:$dir#default" ;;
  *)      echo "  nix run github:nix-community/home-manager -- switch -b pre-nix --flake path:$dir#default" ;;
esac
