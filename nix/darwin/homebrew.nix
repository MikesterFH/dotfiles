# GUI Applications on the Mac come from Homebrew casks, declared from the
# `brew = "cask:…"` fields in applications.toml for the Profile; nix-darwin's
# homebrew module installs them and removes undeclared ones on switch.
# Homebrew itself must already be installed.
{ config, lib, ... }:
let
  cfg  = config.dotfiles.darwin;
  apps = lib.filter (a: lib.elem cfg.profile a.profiles && lib.hasPrefix "cask:" (a.brew or ""))
    (builtins.fromTOML (builtins.readFile ../../home/.chezmoidata/applications.toml)).application;
in {
  options.dotfiles.darwin = {
    profile = lib.mkOption {
      type        = lib.types.enum [ "personal" "dev" "dev-server" ];
      description = "Machine Profile; decides which casks are installed.";
    };
    user = lib.mkOption { type = lib.types.str; description = "The Mac's primary user."; };
  };

  config = {
    system.primaryUser = cfg.user;
    homebrew = {
      enable = true;
      casks  = map (a: lib.removePrefix "cask:" a.brew) apps;
      taps   = lib.unique (lib.concatMap (a: lib.optional (a ? brew_tap) a.brew_tap) apps);
      # "none" until the chezmoi path is gone (plan Task 8): a cleanup would
      # also uninstall every formula the Brewfile and the user installed.
      onActivation.cleanup = "none";
    };
  };
}
