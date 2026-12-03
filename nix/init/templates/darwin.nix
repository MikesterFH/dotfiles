# Written by `nix run github:MikesterFH/dotfiles#init` on the Mac. Answers
# live in identity.nix (rewritten by `init --force`), your own additions in
# local.nix (never touched). `nix flake update` here moves to a newer dotfiles rev.
{
  inputs = {
    dotfiles.url = "github:MikesterFH/dotfiles";
    # nix-darwin's release check wants a matching nixpkgs, so the system gets
    # its own unstable (as nix/darwin does); packages still come from the
    # dotfiles' pinned set (dotfiles.packageSet).
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin = {
      url = "github:nix-darwin/nix-darwin";
      inputs.nixpkgs.follows = "nixpkgs";
    };
    home-manager = {
      url = "github:nix-community/home-manager";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = { dotfiles, nixpkgs, nix-darwin, home-manager, ... }:
    let
      id    = import ./identity.nix;
      local = import ./local.nix;
    in {
      darwinConfigurations.default = nix-darwin.lib.darwinSystem {
        modules = [
          dotfiles.darwinModules.mmbp
          home-manager.darwinModules.home-manager
          (local.system or { })
          {
            dotfiles.darwin = { inherit (id) profile; user = id.username; };
            nixpkgs.config.allowUnfree = true;
            users.users.${id.username}.home = id.homeDirectory;
            # Files chezmoi wrote before are kept as *.pre-nix.
            home-manager.backupFileExtension = "pre-nix";
            home-manager.users.${id.username} = {
              imports = [
                dotfiles.homeManagerModules.default
                (local.home or { })
                # init --harness: isolated AI agents (agentbox, imported by the dotfiles module)
                { programs.agentbox = nixpkgs.lib.mkIf ((id.agentbox or null) != null) {
                    enable = true; inherit (id.agentbox) harnesses defaultHarness defaultBackend; }; }
              ];
              home.stateVersion = "26.05";
              dotfiles = { enable = true; inherit (id) profile sourceDir git; };
            };
          }
        ];
      };
    };
}
