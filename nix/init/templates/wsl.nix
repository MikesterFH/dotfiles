# Written by `nix run github:MikesterFH/dotfiles#init` on NixOS-WSL. Answers
# live in identity.nix (rewritten by `init --force`), your own additions and
# the client's CA certificate / proxy in local.nix (never touched).
# `nix flake update` here moves to a newer dotfiles rev.
{
  inputs = {
    dotfiles.url = "github:MikesterFH/dotfiles";
    nixpkgs.follows = "dotfiles/nixpkgs-unstable";
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    nixos-wsl = {
      url = "github:nix-community/NixOS-WSL";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { dotfiles, nixpkgs, home-manager, nixos-wsl, ... }:
    let
      id    = import ./identity.nix;
      local = import ./local.nix;
    in {
      nixosConfigurations.wsl = nixpkgs.lib.nixosSystem {
        modules = [
          nixos-wsl.nixosModules.default
          dotfiles.nixosModules.wsl
          (local.system or { })
          {
            nixpkgs.hostPlatform = id.system;
            wsl.enable = true;
            wsl.defaultUser = id.username;
            system.stateVersion = id.stateVersion;
          }
        ];
      };

      homeConfigurations.default = home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs { inherit (id) system; config.allowUnfree = true; };
        modules = [
          dotfiles.homeManagerModules.default
          (local.home or { })
          # init --harness: isolated AI agents (agentbox, imported by the dotfiles module)
          { programs.agentbox = nixpkgs.lib.mkIf ((id.agentbox or null) != null) {
              enable = true; inherit (id.agentbox) harnesses defaultHarness defaultBackend; }; }
          {
            home = { inherit (id) username homeDirectory; stateVersion = "26.05"; };
            # GUI Applications and git's credential manager run on the Windows host.
            dotfiles = { enable = true; gui = false; wsl = true; inherit (id) profile sourceDir git; };
          }
        ];
      };
    };
}
