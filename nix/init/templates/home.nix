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
          # init --harness: isolated AI agents (agentbox, imported by the dotfiles module)
          { programs.agentbox = nixpkgs.lib.mkIf ((id.agentbox or null) != null) {
              enable = true; inherit (id.agentbox) harnesses defaultHarness defaultBackend; }; }
          {
            home = { inherit (id) username homeDirectory; stateVersion = "26.05"; };
            # On a WSL distro (Ubuntu) GUI Applications and git's credential
            # manager run on the Windows host.
            dotfiles = { enable = true; gui = !(id.wsl or false); wsl = id.wsl or false; inherit (id) profile sourceDir git; };
          }
        ];
      };
    };
}
