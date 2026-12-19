# nix-darwin system configuration for the Macs (ADR 0027). Its own flake, not an
# output of the root flake, so home-manager consumers of homeManagerModules.default
# never fetch nix-darwin. Outside home/, so chezmoi never deploys it.
#
#   sudo darwin-rebuild switch --flake "path:$HOME/dotfiles/nix/darwin#MMBP"
#
# path:, not a git ref: Nix's libgit2 refuses this repo once
# extensions.relativeworktrees is set (see AGENTS.md), and path: copies only
# this directory to the store.
{
  description = "nix-darwin system configuration for the Macs";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    dotfiles.url = "github:MikesterFH/dotfiles";
  };

  # CI ONLY, never `darwin-rebuild switch` this (user `ci`, placeholder
  # identities, dotfiles from GitHub main). Reference consumer: the Mac itself is
  # set up by `nix run github:MikesterFH/dotfiles#init`, whose local flake
  # imports the same darwinModules.mmbp.
  outputs = { nixpkgs, nix-darwin, home-manager, dotfiles, ... }: {
    darwinConfigurations.MMBP = nix-darwin.lib.darwinSystem {
      modules = [
        dotfiles.darwinModules.mmbp
        home-manager.darwinModules.home-manager
        {
          dotfiles.darwin = { profile = "personal"; user = "ci"; };
          users.users.ci.home = "/Users/ci";
          home-manager.users.ci = {
            imports = [ dotfiles.homeManagerModules.default ];
            home.stateVersion = "26.05";
            dotfiles = {
              enable = true;
              profile = "personal";
              git.work     = { name = "CI Work"; email = "work@example.com"; };
              git.personal = { name = "CI Personal"; email = "personal@example.com"; };
            };
          };
        }
      ];
    };
  };
}
