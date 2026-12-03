# home-manager module: these dotfiles the Nix way, see docs/adr/0021-nix-home-manager-module.md.
# Applications come from home/.chezmoidata/applications.toml (their `nix` field,
# ADR 0023), packages from nixpkgs instead of mise/apt/brew; static configs are
# linked from home/, templates (*.tmpl) are rendered at build time by
# `chezmoi execute-template` with the data `chezmoi init` would produce for the
# Profile. chezmoi never runs on the host.
{ self, hunk, yazi-plugins, nixpkgs-unstable, agentbox }:
{ config, lib, pkgs, ... }:
let
  cfg  = config.dotfiles;
  home = "${self}/home";
  set  = cfg.packageSet;
  host = set.stdenv.hostPlatform;

  # nixpkgs has no LTS marker. Node's LTS lines are the even majors, so take the
  # highest even `nodejs_NN` the package set ships (mise's `node = "lts"`).
  # Between an even major's April release and its LTS promotion in October this
  # picks a not-yet-LTS release; set `dotfiles.nodejs` to override.
  nodeLtsAttr = lib.last (lib.sort (a: b: a < b) (map (n: lib.toInt (lib.removePrefix "nodejs_" n))
    (lib.filter (n: builtins.match "nodejs_[0-9]*[02468]" n != null) (builtins.attrNames set))));
  newestNodeLts = set."nodejs_${toString nodeLtsAttr}";

  # The Profile's Applications with a `nix` field, mapped to packages. A wrong
  # attribute, flake input or module option fails evaluation; a package whose
  # platforms exclude the host (aerospace off macOS) is skipped.
  # On macOS GUI Applications are Homebrew casks (nix/darwin/homebrew.nix).
  applications = lib.filter (a: a ? nix && lib.elem cfg.profile a.profiles
      && !((host.isDarwin || !cfg.gui) && (a.kind or "") == "gui"))
    (builtins.fromTOML (builtins.readFile "${home}/.chezmoidata/applications.toml")).application;

  flakeInputs = { inherit hunk; };
  # Options that install an Application themselves; the package list adds nothing for them.
  moduleOptions = {
    "dotfiles.nodejs" = [ cfg.nodejs ];
    "programs.neovim" = [ ];
  };

  attrPackage = name: attr:
    lib.attrByPath (lib.splitString "." attr)
      (throw "applications.toml: ${name}: nix attribute `${attr}` not in the package set")
      set;
  packagesOf = a:
    if builtins.isString a.nix then [ (attrPackage a.name a.nix) ]
    else if builtins.isList a.nix then map (attrPackage a.name) a.nix
    else if a.nix ? flake then
      let input = flakeInputs.${a.nix.flake} or (throw "applications.toml: ${a.name}: no flake input `${a.nix.flake}`");
      in lib.optional (input.packages ? ${host.system}) input.packages.${host.system}.default
    else if a.nix ? module then
      moduleOptions.${a.nix.module} or (throw "applications.toml: ${a.name}: no module option `${a.nix.module}`")
    else throw "applications.toml: ${a.name}: unknown nix value";

  installs = name: lib.any (a: a.name == name) applications;

  identity = lib.types.submodule {
    options = {
      name  = lib.mkOption { type = lib.types.str; description = "git user.name"; };
      email = lib.mkOption { type = lib.types.str; description = "git user.email"; };
    };
  };

  # Mirrors .chezmoi.toml.tmpl. The Application list is not part of it: it
  # lives in home/.chezmoidata/applications.toml, which chezmoi reads itself.
  # Identities per Profile as in ADR 0004: dev → work+client, else personal+work.
  identities = if cfg.profile == "dev" then [ "work" "client" ] else [ "personal" "work" ];
  chezmoiConfig = pkgs.writeText "chezmoi.json" (builtins.toJSON {
    data = {
      inherit (cfg) profile;
      git = lib.genAttrs identities (id: cfg.git.${id});
    };
  });
  # Rendered for the host's OS even when the build runs elsewhere.
  chezmoiOs = if host.isDarwin then "darwin" else "linux";

  # The whole Target State as `chezmoi apply` would write it for this Profile and
  # OS, minus scripts and externals. Nix links it instead of copying, and
  # installs the Applications itself, so the install manifests are dropped.
  rendered = pkgs.runCommand "dotfiles-target-state" { nativeBuildInputs = [ pkgs.chezmoi ]; } ''
    export HOME="$TMPDIR"
    mkdir $out
    # chezmoi reads archive externals even when excluded; Nix provides them below.
    cp -r ${self} src && chmod -R u+w src && rm src/home/.chezmoiexternal.toml.tmpl
    chezmoi apply --source src --config ${chezmoiConfig} --destination $out \
      --exclude scripts,externals --persistent-state "$TMPDIR/state.boltdb" --force --no-tty \
      --override-data '{"chezmoi":{"os":"${chezmoiOs}","osRelease":{"id":"nixos"}}}'
    rm -rf $out/.bashrc $out/.config/nvim $out/.config/mise $out/.config/homebrew \
      $out/.config/apt-packages.txt
  '';

  # Externals (.chezmoiexternal.toml.tmpl), pinned here instead of refreshed.
  spellFile = name: hash: set.fetchurl { url = "https://ftp.nluug.nl/pub/vim/runtime/spell/${name}"; inherit hash; };
  # tpm only sources the plugins below; nixpkgs has no tpm.
  tpm = set.fetchFromGitHub {
    owner = "tmux-plugins"; repo = "tpm";
    rev   = "e261deb1b47614eed3400089ce7197dc68acc4eb";
    hash  = "sha256-oRKUZNyJYQXlkeQfbEYiltUEBpvdwn2SoEBWHVUNmrA=";
  };
  # tmux.conf's @plugin list: directory name tpm expects → nixpkgs tmuxPlugins attribute.
  tmuxPlugins = {
    tokyo-night-tmux   = "tokyo-night-tmux";
    tmux-online-status = "online-status";
    tmux-battery       = "battery";
    vim-tmux-navigator = "vim-tmux-navigator";
    tmux-sessionx      = "tmux-sessionx";
    tmux-resurrect     = "resurrect";
    tmux-continuum     = "continuum";
    tmux-which-key     = "tmux-which-key";
  };
  tmuxPluginDir = attr: let p = set.tmuxPlugins.${attr}; in "${p}/share/tmux-plugins/${p.pluginName}";
  linkRendered = path: { source = "${rendered}/${path}"; recursive = true; };
in {
  # programs.agentbox, off until a host enables it (init --harness, ADR 0028).
  imports = [ agentbox.homeManagerModules.default ];

  options.dotfiles = {
    enable  = lib.mkEnableOption "these dotfiles, installed the Nix way";
    profile = lib.mkOption {
      type        = lib.types.enum [ "personal" "dev" "dev-server" ];
      default     = "dev-server";
      description = "Machine Profile as in .chezmoi.toml.tmpl; decides which git identities exist.";
    };
    packageSet = lib.mkOption {
      type        = lib.types.pkgs;
      default     = import nixpkgs-unstable { inherit (pkgs.stdenv.hostPlatform) system; inherit (pkgs) config; };
      defaultText = lib.literalExpression "the flake's nixpkgs-unstable input, with the consumer's nixpkgs config";
      example     = lib.literalExpression "pkgs";
      description = ''
        Package set every Application comes from. Defaults to nixpkgs-unstable (close to
        the upstream releases mise installs elsewhere, ADR 0023); pass `pkgs` to use the
        system's nixpkgs instead. The consumer's nixpkgs config (allowUnfree for vscode)
        carries over to the default.
      '';
    };
    nodejs  = lib.mkOption {
      type        = lib.types.package;
      default     = newestNodeLts;
      defaultText = lib.literalExpression "highest even-numbered nodejs_NN in dotfiles.packageSet";
      description = "Node runtime; defaults to the newest LTS line nixpkgs ships, like mise's `node = \"lts\"`.";
    };
    git.work     = lib.mkOption { type = identity; description = "Work identity (every Profile)."; };
    git.personal = lib.mkOption { type = lib.types.nullOr identity; default = null; description = "Personal identity (personal, dev-server)."; };
    git.client   = lib.mkOption { type = lib.types.nullOr identity; default = null; description = "Client identity (dev)."; };
    gui          = lib.mkOption {
      type        = lib.types.bool;
      default     = true;
      description = "Install the Profile's GUI Applications; false on WSL, where they run on the Windows host.";
    };
    sourceDir    = lib.mkOption {
      type        = lib.types.str;
      default     = "${config.home.homeDirectory}/dotfiles";
      defaultText = lib.literalExpression ''"''${config.home.homeDirectory}/dotfiles"'';
      description = "Absolute path of this repo's clone; ~/.config/nvim links into it so lazy.nvim can write lazy-lock.json.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = map (id: {
      assertion = cfg.git.${id} != null;
      message   = "dotfiles.git.${id} must be set for profile ${cfg.profile}.";
    }) identities ++ [{
      assertion = lib.hasPrefix "/" cfg.sourceDir;
      message   = "dotfiles.sourceDir must be an absolute path to the clone, got `${cfg.sourceDir}`.";
    }];

    # git is a Bootstrap Package, not an Application.
    home.packages = lib.filter (lib.meta.availableOn host) (lib.concatMap packagesOf applications)
      ++ [ set.git ];

    programs.neovim = {
      enable      = installs "neovim";
      package     = set.neovim-unwrapped;
      # Pre-26.05 defaults kept explicitly: plugins use the Ruby/Python providers.
      withRuby    = true;
      withPython3 = true;
    };

    # The bashrc inits starship/zoxide/mise itself.
    programs.bash = {
      enable    = true;
      initExtra = builtins.readFile "${home}/dot_bashrc";
    };

    # The repo's own init.lua lives behind the writable ~/.config/nvim link;
    # home-manager's generated one would have to be written through it.
    xdg.configFile."nvim/init.lua".enable = lib.mkForce false;

    # The writable nvim link needs the clone; say so instead of leaving it dangling.
    home.activation.dotfilesSourceDir = lib.hm.dag.entryBefore [ "checkLinkTargets" ] ''
      if [ ! -d ${lib.escapeShellArg "${cfg.sourceDir}/home/dot_config/nvim"} ]; then
        echo "dotfiles.sourceDir=${cfg.sourceDir} has no home/dot_config/nvim; clone the repo there or set dotfiles.sourceDir" >&2
        exit 1
      fi
    '';

    # Nerd Font from home.packages becomes visible to fontconfig.
    fonts.fontconfig.enable = host.isLinux && installs "jetbrains-mono-nerd-font";

    home.file = {
      ".config"       = linkRendered ".config";
      ".local"        = linkRendered ".local";
      ".bash_aliases" = linkRendered ".bash_aliases";
      ".zshrc"        = linkRendered ".zshrc";
      ".zprofile"     = linkRendered ".zprofile";
      ".zsh_aliases"  = linkRendered ".zsh_aliases";
      ".config/nvim".source = config.lib.file.mkOutOfStoreSymlink "${cfg.sourceDir}/home/dot_config/nvim";
      ".local/share/nvim/site/spell/de.utf-8.spl".source = spellFile "de.utf-8.spl" "sha256-c8cQfqM5hWzb6SHeuSpFk5xN5uucByYdobndGfaDo9E=";
      ".local/share/nvim/site/spell/de.utf-8.sug".source = spellFile "de.utf-8.sug" "sha256-E9Ds+Shj2J72DNSopesqWhOg6Pm6jRxqvkerqFcUqUg=";
      ".oh-my-zsh".source = "${set.oh-my-zsh}/share/oh-my-zsh";
      # package.toml's plugin.deps, pinned via the yazi-plugins flake input instead of `ya pkg install`
      ".config/yazi/plugins/git.yazi".source   = "${yazi-plugins}/git.yazi";
      ".config/yazi/plugins/piper.yazi".source = "${yazi-plugins}/piper.yazi";
      ".config/tmux/plugins/tpm".source = tpm;
      # Empty and owned, so a mise config left by chezmoi cannot put mise's
      # tools ahead of Nix's on PATH (bashrc/zshrc still run `mise activate`).
      ".config/mise/config.toml".text = "";
    } // lib.mapAttrs' (dir: attr: lib.nameValuePair ".config/tmux/plugins/${dir}" { source = tmuxPluginDir attr; }) tmuxPlugins
      // lib.optionalAttrs host.isDarwin { "Library" = linkRendered "Library"; };
  };
}
