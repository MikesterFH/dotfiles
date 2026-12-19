# dotfiles

Personal configuration for macOS, Linux (including WSL), and native Windows, deployed and kept in sync via [chezmoi](https://www.chezmoi.io/).

This repo *is* chezmoi's **Source Dir** — its `home/` folder (selected by `.chezmoiroot`) is laid out to mirror `$HOME` using chezmoi's naming convention (e.g. `dot_bashrc` → `~/.bashrc`), not to be cloned and used directly. See `CONTEXT.md` for the vocabulary used throughout this repo and `docs/adr/` for the reasoning behind the bigger decisions (why chezmoi, why this repo is the Source Dir, why copy+apply instead of live symlinks).

## Supported Targets

| Target | What gets deployed |
| --- | --- |
| macOS (nix-darwin) | bash, zsh, tmux, git, starship, wezterm, VS Code, nvim, zed, Yazi, iTerm2; GUI apps as Homebrew casks |
| Linux / NixOS / WSL (Nix) | same as macOS, minus iTerm2 |
| Native Windows (chezmoi) | GUI apps only: wezterm, VS Code, zed, Windows Terminal, GlazeWM/Zebar, Zen, a PowerShell profile, git config, `~\.wslconfig` — CLI work happens in WSL |

macOS, Linux and WSL are set up with Nix (see "Nix setup" below, ADR 0028); the chezmoi steps further down are for native Windows and, until it is removed, the old macOS/Linux path.

WSL is treated as the Linux Target, with two exceptions:

- git uses the Windows host's Git Credential Manager (from Git for Windows, a Bootstrap Package there), so WSL and Windows share one login — see `docs/adr/0029-wsl-git-credentials-via-windows-gcm.md`.
- Resource limits, so builds and agents can't fill C: — see `docs/adr/0032-wsl-resource-limits.md`. `~\.wslconfig` caps new distros' virtual disks at 150 GB; inside a WSL set up with chezmoi (the Nix path does not do this part yet) a `run_onchange_` script (sudo) sets `vm.swappiness=10`, mounts a 60 GB build area at `/mnt/build`, installs a daily `build-cache-cleanup` timer and a `disk-usage-warning` that `.bashrc`/`.zshrc` run at 80 % usage; `~/.cargo/config.toml` builds into `/mnt/build`. An existing distro is capped once by hand from PowerShell: `wsl --shutdown`, then `wsl --manage <distro> --resize 150GB`.

## Installing chezmoi

- **macOS**: `brew install chezmoi`
- **Linux**: `sh -c "$(curl -fsLS get.chezmoi.io)"`
- **Windows (PowerShell)**: `iex "&{$(irm 'https://get.chezmoi.io/ps1')}"`

See [chezmoi's install docs](https://www.chezmoi.io/install/) for other options.

## First-time setup on a new machine

```sh
chezmoi init --apply MikesterFH/dotfiles
```

This clones the repo as your Source Dir (to `~/.local/share/chezmoi`, chezmoi's default), prompts you for a few values, and immediately writes the rendered dotfiles into `$HOME`.

To keep the repo somewhere visible instead, clone it yourself and point `init` at it — that clone then *is* the Source Dir, there's no second copy to keep in sync:

```sh
git clone git@github.com:MikesterFH/dotfiles.git ~/dotfiles
chezmoi init --apply --source ~/dotfiles
```

Either way, `.chezmoi.toml.tmpl` writes the clone's path into `~/.config/chezmoi/chezmoi.toml` as `sourceDir`, so every later `chezmoi` command (`apply`, `update`, `cd`, `edit`) uses it without needing `--source` again.

You'll be prompted once for:

- **profile** — which kind of machine this is: `personal`, `dev`, or `dev-server`. Scopes which git identities you're asked for next, and which Applications get installed. Every Profile gets the CLI tools the configs rely on (delta, starship, neovim, tmux, fzf, zoxide, yazi, glow, bat, lazygit); `personal`/`dev` also get the GUI apps (wezterm, VS Code, Zed, Windows Terminal, iTerm2 — whichever apply to your OS), `dev-server` gets none of those. There's no per-app prompt or per-machine override; a machine needing a different app set needs a distinct profile. See `docs/adr/0004-machine-profiles.md`, `docs/adr/0006-application-category-and-profile-manifests.md` and `docs/adr/0008-cli-tools-are-applications.md` for the full rationale.
- **git identity** — name + email for the git contexts your `profile` uses: `personal`+`work` for `personal`, `work`+`client` for `dev`, `personal`+`work` for `dev-server`. These generate `~/.config/git/config.local.{personal,work,client}` (only the ones your profile needs), which the tracked `~/.config/git/config` switches between automatically via `includeIf`, based on which directory you're in (`~/dev/personal/`, `~/dev/work/`, `~/dev/client/`).

After the prompts, a `run_once_` script installs the prerequisite Bootstrap Packages (`git`, `mise`, plus Homebrew itself on macOS if it isn't already present; PowerShell 7 and `git` on Windows) via your platform's package manager (`brew`/`apt`/`dnf`/`pacman` on macOS/Linux, `winget` on Windows) before the rest of the configs are applied. Docker isn't installed by this workflow on any Target — set it up by hand if you need it.

Every Application is declared once in `home/.chezmoidata/applications.toml`. On the old chezmoi path for macOS and Linux, CLI tools with a mise backend are installed by mise from `~/.config/mise/config.toml`, except where mise has no build for the platform (Nix hosts take every Application from its `nix` field, native Windows gets only GUI Applications); everything else comes from the platform's package manager below. Their versions are locked in `home/dot_config/mise/mise.lock` (deployed next to the config, installed with `mise install --locked`), so every machine gets the same build; `mise upgrade` doesn't change them, a new lockfile through `chezmoi update` does. The `bump lockfiles` workflow opens that lockfile as a PR every Monday, together with the updated `nixpkgs-unstable` for the Nix module, and its drift report compares both paths' versions (the `drift report` workflow runs the same check on every PR touching a lockfile). After adding, removing or re-pinning a mise Application, regenerate the lockfile with `.github/scripts/mise-lock.sh` (on Linux or macOS, not NixOS) or the `mise lock` workflow on your branch; CI's `mise-lock` check fails until then.

On the macOS Target, once Bootstrap and the rest of the Managed Files have run, a `run_onchange_after_` script installs your Profile's remaining Applications (CLI tools mise does not install there, e.g. poppler and ffmpeg; wezterm, VS Code, Zed, iTerm2 as casks) via `brew bundle` against a Homebrew manifest rendered to `~/.config/homebrew/Brewfile`. Since it's `run_onchange_`, editing the Application list and re-running `chezmoi apply` picks up newly-added apps on an already-provisioned machine too, not just on a fresh install.

On the Linux Target, when the distro is Debian-family (Debian, Ubuntu, Pop!\_OS, Linux Mint, elementary OS — matching Bootstrap's own distro detection; no Fedora/Arch Application manifest yet), the same pattern installs your Profile's remaining Applications (system packages such as zsh, file, build-essential, plus poppler-utils and ffmpeg; wezterm, VS Code, Zed) via `apt-get install` against a package list rendered to `~/.config/apt-packages.txt`. Packages your release doesn't ship are skipped and listed as a warning — install those by hand.

On the Windows Target, the same pattern installs your Profile's GUI Applications (Windows is GUI-only, CLI work happens in WSL) via `winget import` against a manifest rendered to `~/.config/winget/packages.json`.

After the Applications and the mise tools, two more `run_onchange_after_` scripts install the plugin layers: tpm and the `@plugin`s from `tmux.conf` into `~/.config/tmux/plugins` (macOS/Linux), and the Yazi plugins pinned in `package.toml` via `ya pkg install` (macOS/Linux; on Nix hosts both come pinned from the flake). Each reruns when its config file changes. See `docs/adr/0008-cli-tools-are-applications.md`.

If you'd rather review what would happen before anything touches your `$HOME`, run `chezmoi init MikesterFH/dotfiles` (no `--apply`) followed by `chezmoi diff`, then `chezmoi apply` once you're happy with it.

### Nix setup (macOS, Linux, WSL)

1. Install Nix (the [Determinate installer](https://install.determinate.systems)); on a client machine import NixOS-WSL instead, or use Ubuntu from the Store plus the installer if custom distros are not allowed.
2. Clone this repo to `~/dotfiles` (or pass `--source-dir`): `~/.config/nvim` links into the clone.
3. Run `nix run github:MikesterFH/dotfiles#init`. It asks the Profile and git identities and writes a private flake to `~/.config/dotfiles/`. Behind a client's TLS-intercepting proxy pass `--ca-cert corp.pem --proxy http://…` (NixOS-WSL only), and for this first run export `NIX_SSL_CERT_FILE=corp.pem` and `https_proxy` (keep them through `sudo -E`), since Nix trusts the cert only after the system switch. To run AI agents isolated with [agentbox](https://github.com/MikesterFH/agentbox) (microVM or bwrap on Linux/WSL, Seatbelt on macOS), add `--harness claude-code --harness copilot …`: `init` switches it on in `identity.nix` and prints the `agentbox login` commands. Per-project `strict` mode goes into `local.nix` as `home.programs.agentbox.projects."/path".mode = "strict";`. A company LiteLLM gateway for pi and opencode goes there too: `home.programs.agentbox.litellm = { url = "https://litellm.corp.example"; caFile = ./corp-ca.pem; };`, then `agentbox login litellm`.
   On WSL, install Git for Windows on the host (`winget install --id Git.Git -e`, or apply these dotfiles there with chezmoi): git in WSL uses its Credential Manager.
4. On a Linux/WSL host that had the chezmoi setup, mise's tools would otherwise stay ahead of Nix's on PATH; the module owns an empty `~/.config/mise/config.toml` (the old one is kept as `.pre-nix`), and `mise implode` removes mise entirely. Run the commands `init` prints: `sudo darwin-rebuild switch …` on the Mac; `sudo nixos-rebuild switch …` and then `nix run github:nix-community/home-manager -- switch -b pre-nix …` on NixOS-WSL; only the latter elsewhere. Files chezmoi wrote before are kept as `*.pre-nix`.

Later: edit `~/.config/dotfiles/local.nix` for machine-specific additions, `nix flake update` in that directory to move to a newer dotfiles revision, `init --force` to change the answers. Rollback is the previous generation (`home-manager generations`, `darwin-rebuild --list-generations`).

### Adding tools and settings on a Nix host

- **Every machine:** an entry in `home/.chezmoidata/applications.toml` (its `nix` field).
- **This machine:** `~/.config/dotfiles/local.nix`, home-manager options under `home`, NixOS options under `system` (NixOS-WSL only), e.g. `home = { programs.htop.enable = true; };`. For packages write `home` as a module: `home = { pkgs, ... }: { home.packages = [ pkgs.azure-cli ]; };`.
- **One project:** a dev shell that direnv loads on `cd` (`docs/adr/0030-devshells-with-direnv.md`):

  ```sh
  nix flake init -t github:MikesterFH/dotfiles   # writes flake.nix and .envrc
  git add flake.nix .envrc                       # a flake only sees tracked files
  direnv allow
  ```

### NixOS (home-manager module)

On a NixOS host there is no chezmoi install path (the module only runs `chezmoi apply` at build time to render the configs): add this repo as a flake input and import `homeManagerModules.default` (`nix/home-module.nix`, ADR 0021). It installs the Profile's Applications from their `nix` field in `applications.toml` and links or renders the configs from `home/`:

```nix
dotfiles = {
  enable  = true;
  profile = "dev-server";               # or "personal" (adds the GUI apps)
  git.work     = { name = "…"; email = "…"; };
  git.personal = { name = "…"; email = "…"; };
  # sourceDir = "/home/me/dotfiles";    # a clone is required: ~/.config/nvim links into it
  # packageSet = pkgs;                  # default: the flake's nixpkgs-unstable input
};
```

Every Application comes from `dotfiles.packageSet`, by default this flake's `nixpkgs-unstable` input (with your nixpkgs config, so `allowUnfree` covers VS Code); set it to `pkgs` to use the system's nixpkgs. `nix/ci/flake.nix` is a minimal consumer that CI builds for every Profile.

### macOS system Nix setup (nix-darwin)

On the Mac, [nix-darwin](https://github.com/nix-darwin/nix-darwin) manages Nix itself, from its own flake in `nix/darwin/` (ADR 0027). It sets the Nix settings (flakes, the saunaController aarch64-linux builder), a weekly garbage collection and store optimisation, the SSH known hosts and Touch ID for `sudo`, installs the GUI Applications as Homebrew casks and runs home-manager for the dotfiles. On the Mac it is applied through the flake `init` writes (`darwinModules.mmbp`); `nix/darwin/flake.nix` is the reference consumer CI evaluates.

```sh
# apply on the Mac (the flake init wrote; never nix/darwin, that is CI's placeholder consumer)
sudo darwin-rebuild switch --flake "path:$HOME/.config/dotfiles#default"

# update dotfiles, nixpkgs and nix-darwin
nix flake update --flake "path:$HOME/.config/dotfiles"
```

Homebrew cleanup is off (`cleanup = "none"`) until the chezmoi path is removed: the first switch adds the casks but uninstalls nothing.

First switch on a Mac that has Nix from the official installer: nix-darwin refuses to overwrite files it doesn't recognise (`/etc/nix/nix.conf`, `/etc/bashrc`, `/etc/zshrc`, `/etc/pam.d/sudo_local`, `/etc/ssh/ssh_known_hosts`, …). Move each one it names to `<file>.before-nix-darwin`, then run the bootstrap with the flake features on the command line, since the moved `nix.conf` had them:

```sh
sudo nix --extra-experimental-features 'nix-command flakes' run nix-darwin -- switch --flake "path:$HOME/.config/dotfiles#default"
```

## Making changes afterward

Don't edit the deployed files in `$HOME` directly — edit the Source Dir (this repo) and re-apply:

```sh
chezmoi edit ~/.bashrc     # opens the Source Dir file for the given target path
chezmoi diff               # preview what would change
chezmoi apply               # write the change into $HOME
```

Every managed file is **copied**, not symlinked — editing the deployed copy in `$HOME` directly won't do anything on the next `chezmoi apply`, and won't feed back into this repo. This is deliberate (see `docs/adr/0003-copy-apply-not-live-symlinks.md`), mainly because native Windows symlinks need admin rights/Developer Mode.

### Pulling changes on another machine

```sh
chezmoi update             # git pull in the Source Dir, then apply
```

If chezmoi warns `config file template has changed, run chezmoi init to regenerate config file`, run `chezmoi init` (it re-renders `~/.config/chezmoi/chezmoi.toml` from `.chezmoi.toml.tmpl` without asking again for answers it already has), then `chezmoi apply`. Skipping it leaves the config's data stale (Profile answers, git identities); the Application list itself comes from `applications.toml` and is always current.

On a Nix host, old Homebrew, apt and mise copies of CLI tools stay installed until you remove them; the cleanup is tracked in #63.

Native Windows is GUI-only since ADR 0028: its CLI tools (`mise`, `psmux` and the winget CLI packages) are no longer managed there and can be uninstalled.

### Yazi previews

Markdown is rendered with Glow; text and code use bat with syntax highlighting
and line numbers. Both run through the Piper plugin. Other previewers remain
unchanged. The configuration and pinned `package.toml` are deployed to
`~/.config/yazi` on macOS, Linux and WSL (native Windows has no Yazi).

`glow` and `bat` are installed as Applications, and `ya pkg install` runs
on apply whenever `package.toml` changes. Debian/Ubuntu name the bat
executable `batcat`; make it available as `bat` on your PATH for these rules.

Yazi needs `file` for MIME detection, and Piper needs `sh`.

## Repo layout

```
.chezmoiroot          # contains "home": chezmoi reads its Source State from home/
home/                 # mirrors $HOME
  dot_*, private_*, *.tmpl, AppData/, Library/, Documents/
  .chezmoiignore      # per OS / Profile: what actually gets deployed
  .chezmoi.toml.tmpl  # the init prompts described above
  .chezmoitemplates/  # shared template partials (VS Code/zed settings reused across OS paths)
  .chezmoiscripts/    # run_* scripts, grouped by OS; creates no directory in $HOME
    unix/  darwin/  linux/  windows/
agents/               # own APM package: skills etc. for every agent harness (ADR 0026)
keyboard/             # Corne ZMK config (ADR 0025)
nix/                  # never deployed by chezmoi
  home-module.nix     # home-manager module for every Nix host (ADR 0021, 0028)
  ci/                 # minimal consumer of the module, built by CI
  templates/          # `nix flake init -t`: project dev shell (ADR 0030)
  darwin/             # nix-darwin config for the Mac's Nix setup (ADR 0027)
docs/  .github/       # ADRs, agent docs, CI
```

- `dot_*`, `private_*`, `run_once_*`, `*.tmpl` — chezmoi-managed files, named per [chezmoi's attribute convention](https://www.chezmoi.io/reference/target-types/). `AppData/`, `Library/`, `Documents/` are real (non-`dot_`) directory names — chezmoi applies literal names as-is.
- The subfolders of `.chezmoiscripts/` are only for orientation: each script still guards itself with an OS check in its template, so the folder name alone doesn't decide where it runs.
- `.github/workflows/ci.yml` — a 3-OS matrix (macOS/Linux/Windows) that applies this repo to a throwaway directory and asserts the Target-specific file set is correct on every push/PR.

## Existing config on a machine

**On a brand-new machine with no prior dotfiles setup, you don't need to do anything extra** — `chezmoi apply` only ever writes to the specific paths this repo manages, and there's nothing there to lose.

**If you have existing config at any of the paths this repo manages** — hand-written files, or symlinks left by this repo's old pre-chezmoi `install.sh` — `chezmoi apply` will silently overwrite them; chezmoi does not prompt per-file. Run `chezmoi init MikesterFH/dotfiles` (without `--apply`) and `chezmoi diff` first to see exactly what would be overwritten, back up anything you'd miss, then `chezmoi apply`. Old `install.sh` symlinks are simply replaced by real files.
