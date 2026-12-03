# Written by `nix run github:MikesterFH/dotfiles#init`. Answers live in
# identity.nix (rewritten by `init --force`), your own additions in local.nix
# (never touched). `nix flake update` here moves to a newer dotfiles rev.
{
  inputs = {
    dotfiles.url = "github:MikesterFH/dotfiles";
    nixpkgs.follows = "dotfiles/nixpkgs-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { dotfiles, nixpkgs, home-manager, ... }:
    let
      id    = import ./identity.nix;
      local = import ./local.nix;
    in {
      homeConfigurations.default = home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs { inherit (id) system; config.allowUnfree = true; };
        modules = [
          dotfiles.homeManagerModules.default
          (local.home or { })
          {
            home = { inherit (id) username homeDirectory; stateVersion = "26.05"; };
            dotfiles = { enable = true; inherit (id) profile sourceDir git; };
          }
        ];
      };
    };
}
