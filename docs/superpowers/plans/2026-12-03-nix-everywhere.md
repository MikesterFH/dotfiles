# Nix Everywhere Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** macOS (nix-darwin), NixOS and WSL get programs and configs from home-manager, set up per machine by an `init` app; native Windows keeps a GUI-only chezmoi path.

**Architecture:** `nix/home-module.nix` grows to chezmoi parity on macOS/Linux and keeps rendering `home/` templates with `chezmoi execute-template`. The root flake exports that module, a NixOS-WSL base module, the MMBP darwin module and an `init` app that writes a private local consumer flake to `~/.config/dotfiles/`. No host list or identity is ever committed.

**Tech Stack:** Nix flakes, home-manager, nix-darwin (+ `homebrew` module), NixOS-WSL, chezmoi (template rendering, Windows), bash, GitHub Actions.

**Spec:** `docs/superpowers/specs/2026-12-03-nix-everywhere-design.md`

## Global Constraints

- `home/.chezmoidata/applications.toml` stays the only Application list; nothing duplicates it in Nix.
- No config file is rewritten in Nix; every config comes from `home/` (linked or rendered).
- No host names, git identities, certificates or proxies in the repo.
- The root flake gains no input that home-manager-only consumers did not already fetch (nix-darwin, NixOS-WSL stay out of it; ADR 0027).
- Profiles: `personal`, `dev`, `dev-server`. Identity mapping per ADR 0004: personal → personal+work, dev → work+client, dev-server → personal+work.
- Commit subjects `dotfiles: …` / `docs: …`, body says why, no trailer lines (AGENTS.md).
- Linux packages come from `dotfiles.packageSet` (nixpkgs-unstable default).

## Review Focus

1. A Target that was managed by chezmoi: home-manager refuses to overwrite existing files ("would be clobbered") → `init` prints the switch command with `-b pre-nix`; covered in Task 4.
2. Re-running `init` over an existing `~/.config/dotfiles/` must not lose hand-added cert/proxy settings → `init` refuses without `--force` and then keeps `local.nix`; covered in Task 4.
3. The clone is not at the path the writable nvim link points to → evaluation fails with a message naming `dotfiles.sourceDir`, not a dangling link; covered in Task 2.
4. A client WSL behind a TLS-intercepting proxy cannot fetch from cache.nixos.org before the cert is installed → `init` asks for the cert/proxy before the first switch and the NixOS-WSL system switch comes first; covered in Task 4.
5. `dev` Profile on a box without the client identity answered → `init` rejects empty name/email; covered in Task 4.

---

### Task 0: Remove DevPod support

Independent of Nix; done first so later tasks never carry `devpod` branches.

**Files:**
- Modify: `home/.chezmoi.toml.tmpl` (drop the `devpod` data key and its detection), `home/.chezmoiignore`, `home/.chezmoiexternal.toml.tmpl`, every script under `home/.chezmoiscripts/` that guards on `devpod`, `.github/scripts/ci-answers/*.toml`, `.github/workflows/ci.yml`, `nix/home-module.nix` (`devpod = false` in `chezmoiConfig`), `CONTEXT.md`, `AGENTS.md`, `README.md`
- Modify (append **Update** paragraph, never rewrite): `docs/adr/0001-*`, `0004-*`, `0011-*`, `0012-*`

- [ ] **Step 1:** `grep -rn -i devpod --exclude-dir=.git --exclude-dir=superpowers .` lists every hit (baseline).
- [ ] **Step 2:** Remove each hit; a `{{ if not .devpod }}` guard collapses to its body, a `{{ if .devpod }}` branch is deleted.
- [ ] **Step 3:** Run the AGENTS.md render loop for all Profiles and the Windows render. Expected: PASS, and Step 1's grep returns only ADR **Update** lines and this plan/spec.
- [ ] **Step 4:** Commit `dotfiles: drop DevPod support`.

### Task 1: `dev` Profile and OS-aware rendering in the module

**Files:**
- Modify: `nix/home-module.nix`
- Modify: `nix/ci/flake.nix`
- Modify: `.github/workflows/ci.yml` (job `nix-module`)
- Modify: `docs/adr/0021-nix-home-manager-module.md` (append **Update** paragraph)

**Interfaces:**
- Produces: option `dotfiles.git.client` (type `identity`, required only when `profile = "dev"`); `dotfiles.profile` accepts `"dev"`; `chezmoiConfig` data gains `chezmoi.os` = `"darwin"` on Darwin hosts, `"linux"` otherwise; `nix/ci` output `homeConfigurations.dev`.

- [ ] **Step 1:** In `nix/ci/flake.nix` add `dev = consumer "dev";` with `git.client = { name = "CI Client"; email = "client@example.com"; }` passed for it, and add `./nix/ci#homeConfigurations.dev.activationPackage` to the CI build line.
- [ ] **Step 2:** Run `nix build --no-link --override-input dotfiles "path:$PWD" ./nix/ci#homeConfigurations.dev.activationPackage`. Expected: FAIL (profile enum / missing `git.client`).
- [ ] **Step 3:** Extend the module: `"dev"` in the profile enum, `git.client` option, `git.personal` only required for personal/dev-server, `git.client` only for dev (assertion messages name the option). Pass identities into `chezmoiConfig` per the ADR 0004 mapping and add `chezmoi.os` (via `--override-data` or the config's data block, whichever `execute-template` honours for `.chezmoi.os`).
- [ ] **Step 4:** Render check: build `dev` and confirm `home-files/.config/git/config.local.client` exists and `config.local.personal` does not (`ls $(nix build --print-out-paths …)/home-files/.config/git`).
- [ ] **Step 5:** Build all three Profiles (command from Step 2 for personal, dev, dev-server). Expected: PASS.
- [ ] **Step 6:** Commit `dotfiles: dev Profile and per-OS template data in the Nix module`.

### Task 2: Config parity with chezmoi on Linux and macOS

**Files:**
- Modify: `nix/home-module.nix`
- Modify: `.github/scripts/assert-unix.sh` (add `nix` mode)
- Modify: `.github/workflows/ci.yml` (run the asserts on each built Profile's `home-files`)

**Interfaces:**
- Consumes: Task 1 options.
- Produces: option `dotfiles.sourceDir` (type `str`, absolute path of the clone, default `"${config.home.homeDirectory}/dotfiles"`); `assert-unix.sh <dest> <profile> nix` skips the checks for install manifests (Brewfile, apt list, mise config) and everything else stays identical.

- [ ] **Step 1:** Add the `nix` mode to `assert-unix.sh` and the CI step `.github/scripts/assert-unix.sh "$out/home-files" "$p" nix` for every Profile. Run it locally on `personal`. Expected: FAIL, listing the missing files (zsh, wezterm, cheatsheet, Code/zed, tmux…).
- [ ] **Step 2:** Add the missing configs to `home.file`, rendered with `render` when `.tmpl`: `dot_zshrc.tmpl`, `dot_zprofile`, `dot_zsh_aliases` (and `programs.zsh.enable`), `dot_config/wezterm`, `dot_config/cheatsheet`, `dot_config/Code` + `dot_config/zed` on Linux and `Library/Application Support/{Code,iTerm2}` on Darwin (both from `.chezmoitemplates/`), `dot_config/aerospace` on Darwin, `private_dot_local` contents. GUI configs only when the Profile has the Application (`installs`), same rule as `home/.chezmoiignore`.
- [ ] **Step 3:** tmux: replace the tpm script with `programs.tmux.plugins` for the plugins `tmux.conf` loads; drop the tpm `run` line via a Nix-side guard only if the file cannot stay as is (keep one `tmux.conf`).
- [ ] **Step 4:** `~/.config/nvim` becomes `config.lib.file.mkOutOfStoreSymlink "${cfg.sourceDir}/home/dot_config/nvim"`; add an assertion that `cfg.sourceDir` is absolute, with a message naming `dotfiles.sourceDir`.
- [ ] **Step 5:** Run Step 1's asserts for all Profiles. Expected: PASS.
- [ ] **Step 6:** Commit `dotfiles: Nix module reaches config parity with chezmoi`.

### Task 3: NixOS-WSL base module

**Files:**
- Create: `nix/wsl-module.nix`
- Modify: `flake.nix` (export only, no new input)
- Modify: `nix/ci/flake.nix` (input `nixos-wsl`, output `nixosConfigurations.wsl`)
- Modify: `.github/workflows/ci.yml`

**Interfaces:**
- Produces: `nixosModules.wsl` — enables `programs.nix-ld`, `programs.zsh`, `nix.settings.experimental-features = [ "nix-command" "flakes" ]`; expects the consumer to import `nixos-wsl.nixosModules.default` and set `wsl.enable`/`wsl.defaultUser`.

- [ ] **Step 1:** Add `nixosConfigurations.wsl` to `nix/ci` (NixOS-WSL + `dotfiles.nixosModules.wsl` + home-manager NixOS module with the `dev` consumer) and the CI line `nix build --no-link … ./nix/ci#nixosConfigurations.wsl.config.system.build.toplevel`. Run it. Expected: FAIL (`nixosModules.wsl` missing).
- [ ] **Step 2:** Write `nix/wsl-module.nix` and export it from `flake.nix`.
- [ ] **Step 3:** Run Step 1's build. Expected: PASS.
- [ ] **Step 4:** Commit `dotfiles: NixOS-WSL base module`.

### Task 4: `init` app

**Files:**
- Create: `nix/init/init.sh`, `nix/init/templates/home.nix`, `nix/init/templates/wsl.nix`, `nix/init/test.sh`
- Modify: `flake.nix` (`apps.<system>.init` for x86_64-linux, aarch64-linux, aarch64-darwin, via `writeShellApplication`; this needs a nixpkgs, use the existing `nixpkgs-unstable` input)
- Modify: `.github/workflows/ci.yml`

**Interfaces:**
- Consumes: Tasks 1–3 (`homeManagerModules.default`, `nixosModules.wsl`). The darwin template comes in Task 5; until then Darwin exits with "not supported yet".
- Produces: CLI `init [--profile P] [--git-<id>-name N --git-<id>-email E]… [--source-dir D] [--ca-cert FILE] [--proxy URL] [--dir DIR] [--force]`; missing values are prompted. Writes to `DIR` (default `~/.config/dotfiles`): `flake.nix` (inputs `dotfiles` = `github:MikesterFH/dotfiles` pinned by the generated `flake.lock`, `home-manager`, plus `nixos-wsl` or `nix-darwin` by platform), `identity.nix` (generated answers), `local.nix` (empty attrset, user-owned, never overwritten). Platform detection: Darwin → darwin template; `/etc/NIXOS` + `WSL_DISTRO_NAME` → wsl template (system + home); otherwise home template only. Last line printed is the exact switch command(s), each home-manager one with `-b pre-nix`; on NixOS-WSL the `sudo nixos-rebuild switch --flake DIR#wsl` line comes first.

- [ ] **Step 1:** Write `nix/init/test.sh` asserting, for a temp `--dir`: non-interactive run for each Profile writes the three files; `identity.nix` contains the given emails; `dev` without `--git-client-email` exits non-zero with a message naming it; a second run without `--force` exits non-zero and leaves files untouched; `--force` rewrites `flake.nix`/`identity.nix` but keeps a modified `local.nix` byte-identical; `--ca-cert`/`--proxy` end up in the wsl template's `local.nix` only on first creation; output's last lines contain `-b pre-nix`.
- [ ] **Step 2:** Run `bash nix/init/test.sh`. Expected: FAIL (no script).
- [ ] **Step 3:** Implement `init.sh` and the templates.
- [ ] **Step 4:** Run `bash nix/init/test.sh`. Expected: PASS.
- [ ] **Step 5:** CI: run `test.sh`, then generate a `dev` home consumer and build it with `--override-input dotfiles "path:$GITHUB_WORKSPACE"`. Expected: PASS.
- [ ] **Step 6:** Commit `dotfiles: init app writes a private per-machine consumer flake`.

### Task 5: MMBP on nix-darwin + home-manager + Homebrew casks

**Files:**
- Create: `nix/darwin/homebrew.nix`, `nix/init/templates/darwin.nix` (Darwin branch of `init`, extend `nix/init/test.sh`)
- Modify: `nix/darwin/configuration.nix`, `nix/darwin/flake.nix` (becomes the CI/reference consumer, gains `home-manager` and `dotfiles` inputs), `flake.nix` (export `darwinModules.mmbp` as plain files, no nix-darwin input)
- Modify: `.github/workflows/ci.yml` (keep evaluating the drvPath)
- Modify: `docs/adr/0027-nix-darwin-system-config.md` (**Update** paragraph)

**Interfaces:**
- Produces: `darwinModules.mmbp` = `configuration.nix` + `homebrew.nix`; options `dotfiles.darwin.profile` (enum as above) and `dotfiles.darwin.user` (str). `homebrew.nix` sets `homebrew.enable`, `homebrew.casks` = every `brew = "cask:…"` of the Profile's Applications (tap prefix stripped into `homebrew.taps` from `brew_tap`), `homebrew.onActivation.cleanup = "zap"`.

- [ ] **Step 1:** In `nix/darwin/flake.nix` wire home-manager's darwin module + `homeManagerModules.default` + `darwinModules.mmbp` with CI identities; add a CI check `nix eval --json …#darwinConfigurations.MMBP.config.homebrew.casks` comparing against `jq` over `applications.toml` for `personal`. Run it. Expected: FAIL.
- [ ] **Step 2:** Implement `homebrew.nix` and the exports.
- [ ] **Step 3:** Run Step 1's check and `nix eval --raw …MMBP.system.drvPath`. Expected: PASS.
- [ ] **Step 4:** Manual on the Mac (user): `nix run …#init`, then the printed `darwin-rebuild switch`; nvim, tmux, yazi, lazygit, wezterm start clean; `darwin-rebuild --list-generations` shows the rollback point.
- [ ] **Step 5:** Commit `dotfiles: MMBP gets programs, configs and casks from nix-darwin`.

### Task 6: Native Windows becomes GUI-only

**Files:**
- Modify: `home/.chezmoidata/applications.toml` (drop `winget` from `kind = "cli"` entries; header comment)
- Delete: `home/.chezmoiscripts/windows/run_onchange_after_install-mise-tools.ps1.tmpl`, `…/run_onchange_after_install-yazi-plugins.ps1.tmpl`, `…/run_after_set-yazi-env-windows.ps1.tmpl`, `…/run_after_copy-nvim-windows.ps1.tmpl`, `home/dot_psmux.conf`
- Modify: `home/.chezmoiignore`, `.github/scripts/assert-windows.ps1`, `home/.chezmoitemplates/applications.json` if it filters mise on Windows

- [ ] **Step 1:** Update `assert-windows.ps1` to expect no CLI tool manifests/configs (nvim, yazi, psmux, mise) and the GUI configs unchanged. Run the Windows render+assert from AGENTS.md via `--override-data '{"chezmoi":{"os":"windows"}}'` on the render, and CI. Expected: FAIL.
- [ ] **Step 2:** Make the deletions and edits above; keep the catch-all skip list in `.chezmoiignore` and both assert scripts in sync.
- [ ] **Step 3:** Re-run the asserts (Windows in CI, unix locally per AGENTS.md loop). Expected: PASS, unix asserts unchanged.
- [ ] **Step 4:** Commit `dotfiles: native Windows keeps only GUI Applications`.

### Task 7: ADR, glossary, docs

**Files:**
- Create: `docs/adr/0028-nix-deploys-macos-linux-wsl.md`
- Modify: `CONTEXT.md` (Target, Bootstrap Package, Application, Profile: Nix host, `init`), `AGENTS.md` (workflow + verify section), `README.md` (bootstrap: install Nix or import NixOS-WSL, `nix run github:MikesterFH/dotfiles#init`, run the printed command)

- [ ] **Step 1:** Write ADR 0028: supersedes ADR 0001 for macOS/Linux/WSL, updates 0021/0027; consequences include the gated removal (Task 8) and the end of DevPod support (Task 0).
- [ ] **Step 2:** Update the docs; check every command in README against Task 4's printed output.
- [ ] **Step 3:** Commit `docs: ADR 0028 and bootstrap docs for the Nix path`.

### Task 8 (gated): Remove the macOS/Linux chezmoi install path

Only after the user confirms MMBP and one WSL client ran on Nix for a while (spec: migration step 3). With DevPod gone (Task 0), the whole macOS/Linux chezmoi install path goes; chezmoi remains for native Windows only.

**Files:**
- Delete: `home/.chezmoiscripts/{darwin,linux,unix}/` install scripts, `home/dot_config/homebrew/` (Brewfile), `home/dot_config/empty_apt-packages.txt.tmpl`, the unix mise config if no Nix host uses mise
- Modify: `home/.chezmoiignore`, `.github/scripts/assert-unix.sh`, `.github/workflows/ci.yml` (macOS chezmoi job → removed)

- [ ] **Step 1:** Decide per remaining unix file whether the Nix module now owns it (then chezmoi ignores it on macOS/Linux).
- [ ] **Step 2:** Adjust asserts to the reduced chezmoi scope; run the AGENTS.md render loop. Expected: FAIL, then PASS after Step 3.
- [ ] **Step 3:** Delete/edit as listed.
- [ ] **Step 4:** Commit `dotfiles: drop the chezmoi install path on Nix-managed Targets`.

### Task 9: Wire in agentbox (done; harness choice in identity.nix, see ADR 0028 update)

Only once agentbox (`docs/superpowers/specs/2026-12-03-agentbox-design.md`) has a release; it gets its own plan.

**Files:**
- Modify: `flake.nix` (input `agentbox`), `nix/home-module.nix` (`dotfiles.agentbox.enable`, pass-through of `harnesses`, `defaultHarness`, `defaultBackend`), `nix/init/init.sh` + templates + `nix/init/test.sh`, `nix/ci/flake.nix`

- [ ] **Step 1:** Extend `test.sh`: `init --harness claude-code --harness copilot --default-harness claude-code` writes both into `identity.nix`; an unknown harness exits non-zero naming the allowed four; output lists `agentbox login anthropic` and `agentbox login github-copilot`. Run: FAIL.
- [ ] **Step 2:** Implement in `init` and the module; build the `dev` consumer with `dotfiles.agentbox.enable = true` in CI.
- [ ] **Step 3:** Run `test.sh` and the CI build. Expected: PASS.
- [ ] **Step 4:** Commit `dotfiles: wire agentbox into the Nix module and init`.
