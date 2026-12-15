{
  description = "Dotfiles: chezmoi source repo, plus a home-manager module that installs the same tools and configs the Nix way";

  # The module installs the Applications from home/.chezmoidata/applications.toml; the
  # inputs are their default package set, hunk (not in nixpkgs) and the yazi plugins.
  # Nothing outside home/ is deployed by chezmoi, so this file and nix/ never reach $HOME.
  inputs.hunk.url = "github:modem-dev/hunk";
  # yazi plugins from package.toml (`ya pkg install` never runs on Nix). Keep the rev
  # equal to the one in home/dot_config/yazi/package.toml.
  inputs.yazi-plugins = {
    url   = "github:yazi-rs/plugins/9166202cc1694c98bac3a639874d6f4c0eaa2dab";
    flake = false;
  };

  # Default package set for every Application (ADR 0023): close to the upstream releases
  # mise installs elsewhere. A consumer can pass its own via `dotfiles.packageSet`.
  inputs.nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  # Isolated AI agent sessions; its home-manager module is imported by ours and
  # stays off until a host sets programs.agentbox (init --harness does).
  inputs.agentbox = {
    url = "github:MikesterFH/agentbox";
    inputs.nixpkgs.follows = "nixpkgs-unstable";
  };

  outputs = { self, hunk, yazi-plugins, nixpkgs-unstable, agentbox }: {
    homeManagerModules.default = import ./nix/home-module.nix { inherit self hunk yazi-plugins nixpkgs-unstable agentbox; };
    # System layer for NixOS-WSL on client machines; needs no extra input.
    nixosModules.wsl = import ./nix/wsl-module.nix;
    # The MMBP's nix-darwin system (ADR 0027) plus its Homebrew casks; plain
    # files, so consumers of the other outputs never fetch nix-darwin.
    darwinModules.mmbp.imports = [ ./nix/darwin/configuration.nix ./nix/darwin/homebrew.nix ];

    # `nix flake init -t github:MikesterFH/dotfiles`: a project dev shell (ADR 0030).
    templates.default = { path = ./nix/templates/devshell; description = "Dev shell loaded by direnv"; };

    # `nix run github:MikesterFH/dotfiles#init`: writes the per-machine flake.
    apps = nixpkgs-unstable.lib.genAttrs [ "x86_64-linux" "aarch64-linux" "aarch64-darwin" ] (system:
      let pkgs = nixpkgs-unstable.legacyPackages.${system}; in {
        init = {
          type = "app";
          program = pkgs.lib.getExe (pkgs.writeShellApplication {
            name = "dotfiles-init";
            runtimeInputs = [ pkgs.coreutils pkgs.gnused ];
            text = ''
              export DOTFILES_INIT_TEMPLATES=${./nix/init/templates}
              exec ${pkgs.bash}/bin/bash ${./nix/init/init.sh} "$@"
            '';
          });
        };
      });
  };
}
