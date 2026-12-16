# NixOS module: the system layer of a NixOS-WSL distro on a client machine
# (docs/superpowers/specs/2026-12-03-nix-everywhere-design.md). The consumer
# imports NixOS-WSL itself and sets wsl.enable / wsl.defaultUser; the dotfiles
# arrive through the standalone home-manager configuration, not from here.
{ pkgs, ... }:
{
  nix.settings.experimental-features = [ "nix-command" "flakes" ];
  # VS Code's Remote-WSL server and Mason's downloaded LSPs are generic Linux binaries.
  programs.nix-ld.enable = true;
  programs.zsh.enable = true;
  # The bashrc sets LANG=de_CH.UTF-8, which NixOS does not generate by default.
  i18n.extraLocales = [ "de_CH.UTF-8/UTF-8" ];
  # home-manager needs git to fetch the dotfiles flake; VS Code's Remote-WSL
  # extension fetches its server with wget.
  environment.systemPackages = [ pkgs.git pkgs.wget ];
}
