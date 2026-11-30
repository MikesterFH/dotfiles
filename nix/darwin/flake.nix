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
  };

  outputs = { nixpkgs, nix-darwin, ... }: {
    darwinConfigurations.MMBP = nix-darwin.lib.darwinSystem {
      modules = [ ./configuration.nix ];
    };
  };
}
