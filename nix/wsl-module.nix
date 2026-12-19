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
  # home-manager needs git to fetch the dotfiles flake.
  environment.systemPackages = [ pkgs.git ];
}
