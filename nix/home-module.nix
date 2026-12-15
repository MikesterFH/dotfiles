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
    "programs.direnv" = [ ];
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
      # Git credentials through the Windows host's GCM (ADR 0029).
      inherit (cfg) wsl;
      git = lib.genAttrs identities (id: cfg.git.${id});
      # APM fails on a read-only local package, so the manifest points at the
      # writable copy home.activation.apm makes of ${self}/agents.
      apmAgentsPath = apmAgentsCopy;
    };
  });
  apmAgentsCopy = "${config.home.homeDirectory}/.apm/packages/dotfiles-agents";
  # APM's second home for agentbox sandboxes, and the seed made from it.
  agentboxSeed     = config.programs.agentbox.enable && installs "apm";
  agentboxApmHome  = "${config.home.homeDirectory}/.apm/agentbox-home";
  agentboxHomeSeed = "${config.home.homeDirectory}/.apm/agentbox-seed";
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
      --override-data '{"chezmoi":{"os":"${chezmoiOs}","osRelease":{"id":"nixos"},"homeDir":"${config.home.homeDirectory}"}}'
    rm -rf $out/.bashrc $out/.config/nvim $out/.config/mise $out/.config/homebrew \
      $out/.config/apt-packages.txt
  '';

  # Agent harness config via APM (docs/adr/0026-agent-config-via-apm.md). The
  # manifest (in the rendered Target State, not linked) points at apmAgentsCopy;
  # apm-sync.json carries the rerun hash (over ${self}/agents) and the ${VAR}s to
  # unset, read with jq at activation.
  apmManifest = "${rendered}/.apm/apm.yml";
  apmSync = pkgs.runCommand "apm-sync.json" { nativeBuildInputs = [ pkgs.chezmoi ]; } ''
    export HOME="$TMPDIR"
    chezmoi execute-template --source ${self} --config ${chezmoiConfig} \
      --override-data '{"chezmoi":{"os":"${chezmoiOs}"}}' \
      < ${home}/.chezmoitemplates/apm-sync.json > $out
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
    wsl          = lib.mkOption {
      type        = lib.types.bool;
      default     = false;
      description = "The host is a WSL distro: git gets its credentials from the Windows host's Git Credential Manager (ADR 0029).";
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

    # Per-project dev shells (ADR 0030); nix-direnv caches them and keeps them
    # from being garbage collected. The bashrc/zshrc hook direnv themselves.
    programs.direnv = {
      enable                = installs "direnv";
      package               = set.direnv;
      nix-direnv.enable     = true;
      enableBashIntegration = false;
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

    # The Nix counterpart of the run_onchange_after_sync-apm-packages script
    # (ADR 0026): APM writes into the harnesses' own, mutable dirs, so it runs at
    # activation, not at build time. The manifest is copied, not linked:
    # `apm compile -g` refuses a symlinked apm.yml. agents/ is copied out of the
    # store with write permission: APM fails on a read-only local package
    # ("open() missing required argument 'flags'", microsoft/apm#5544; drop the
    # copy and apmAgentsPath once that is fixed). Reruns when the hash of
    # manifest + agents/ changes; the stamp is only written on success, and a
    # failure (name clash with an unmanaged skill, an MCP entry edited in a
    # harness) warns instead of failing the switch, so the next switch retries.
    #
    # With agentbox on, APM also deploys into a second, otherwise empty home, and
    # its harness dirs (without APM's own bookkeeping) become agentbox's homeSeed,
    # copied into every sandbox home at session start: sandboxes get exactly the
    # repo's agent config, never native experiments or anything else of ~/.claude.
    home.activation.apm = lib.mkIf (installs "apm") (lib.hm.dag.entryAfter [ "writeBoundary" ] ''
      if [[ ! -v DRY_RUN ]]; then
        apmStamp="$HOME/.apm/.dotfiles-sync"
        apmHash="$(${pkgs.jq}/bin/jq -r .hash ${apmSync})${lib.optionalString agentboxSeed " agentbox"}"
        ${pkgs.coreutils}/bin/install -Dm0644 ${apmManifest} "$HOME/.apm/apm.yml"
        if [[ "$(cat "$apmStamp" 2>/dev/null)" != "$apmHash" ]]; then
          ${pkgs.coreutils}/bin/rm -rf "${apmAgentsCopy}"
          ${pkgs.coreutils}/bin/mkdir -p "$HOME/.apm/packages"
          ${pkgs.coreutils}/bin/cp -R --no-preserve=mode ${self}/agents "${apmAgentsCopy}"
          # $1: the home APM deploys into.
          apmDeploy() (
            # APM resolves ''${VAR} for Claude Code at install time; unset, the
            # reference stays in ~/.claude.json instead of the secret.
            for v in $(${pkgs.jq}/bin/jq -r '.secrets[]' ${apmSync}); do unset "$v"; done
            export PATH="${lib.makeBinPath [ set.git ]}:$PATH" HOME="$1"
            cd "$HOME"
            ${lib.getExe set.apm-cli} install -g && ${lib.getExe set.apm-cli} compile -g
          )
          if apmDeploy "$HOME" ${lib.optionalString agentboxSeed ''&& (
            ${pkgs.coreutils}/bin/install -Dm0644 ${apmManifest} "${agentboxApmHome}/.apm/apm.yml"
            apmDeploy "${agentboxApmHome}" &&
              ${pkgs.coreutils}/bin/rm -rf "${agentboxHomeSeed}" && ${pkgs.coreutils}/bin/mkdir -p "${agentboxHomeSeed}" &&
              ${pkgs.findutils}/bin/find "${agentboxApmHome}" -mindepth 1 -maxdepth 1 ! -name '.apm*' ! -name .cache \
                -exec ${pkgs.coreutils}/bin/cp -R {} "${agentboxHomeSeed}/" ';'
          )''}; then
            echo "$apmHash" > "$apmStamp"
          else
            warnEcho "apm install -g failed; agent config not deployed (see above). Retried on the next switch."
          fi
        fi
      fi
    '');
    programs.agentbox.homeSeed = lib.mkIf agentboxSeed agentboxHomeSeed;
  };
}
