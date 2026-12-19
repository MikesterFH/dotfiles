# Dotfiles

Personal configuration for macOS, Linux (incl. WSL), and native Windows, deployed and kept in sync via chezmoi.

## Language

**Source Dir**:
This repo itself — chezmoi's source-of-truth directory. One clone per machine (wherever `chezmoi init` was pointed; recorded as `sourceDir` in the chezmoi config), never a second working copy beside it. Its `home/` folder (chosen via `.chezmoiroot`) mirrors `$HOME` (e.g. `home/dot_bashrc` → `~/.bashrc`); repo meta (docs, CI, helper scripts) lives beside it.
_Avoid_: dotfiles folder, source tree, repo root

**Target State**:
The desired content chezmoi computes from the Source Dir and writes into `$HOME` when you run `chezmoi apply`.
_Avoid_: destination, output, applied state

**Managed File**:
A file chezmoi copies from the Source Dir into the Target State. The default for every file in this repo — not a symlink.
_Avoid_: symlinked file, linked config

**Windows Target**:
Native Windows (PowerShell), one of the three deployment targets and the only one chezmoi still installs: GUI Applications and Windows-side configs only. WSL is classified as the Linux Target, not the Windows Target; on client machines it runs NixOS-WSL (ADR 0028). Its special cases are git credentials, forwarded to the Windows host's Git Credential Manager (`docs/adr/0029-wsl-git-credentials-via-windows-gcm.md`), and the disk and memory limits that keep builds from filling C: (`docs/adr/0032-wsl-resource-limits.md`).
_Avoid_: Windows (ambiguous alone), WSL Target

**Bootstrap Package**:
A prerequisite tool — `git`, `mise`, and the platform's own package manager where it isn't preinstalled (Homebrew on the macOS Target; apt and winget already ship with their OS) — installed once per machine via `run_once_before_install-packages.*`, profile-independent. Strictly what chezmoi/dev work needs before anything else can run, not "software I always want" (that's an Application).
_Avoid_: dependency, tool install, Application (see below)

**Application**:
Software a machine needs beyond the Bootstrap Package minimum — CLI tools the configs rely on (delta, starship, tmux, yazi, …), GUI apps (e.g. wezterm, VS Code, Zed), system packages and the language runtimes alike. Each is declared once, with the Profiles that get it and where it comes from on each platform; every installation path derives from that one declaration. On a Nix host (macOS, Linux, WSL) it comes from nixpkgs, GUI apps on macOS as Homebrew casks; on the Windows Target only GUI Applications, from winget (ADR 0028). See `docs/adr/0006-application-category-and-profile-manifests.md`, `docs/adr/0008-cli-tools-are-applications.md` and `docs/adr/0023-applications-from-one-data-file.md`.
_Avoid_: package, tool (when meaning this specifically), Bootstrap Package (see above)

**Profile**:
A `chezmoi init` prompt (`personal` | `dev` | `dev-server`) scoping which git identities, GUI configs, and Applications a given physical machine gets, orthogonal to the Target. Deviation within a Profile isn't supported — two machines needing different Applications need two distinct Profiles (e.g. `personal-laptop`, `personal-desktop`), not a per-machine override. See `docs/adr/0004-machine-profiles.md` and `docs/adr/0006-application-category-and-profile-manifests.md`.
On Nix hosts it is an answer to `init` (`nix run github:MikesterFH/dotfiles#init`), stored in the machine's private flake under `~/.config/dotfiles/`.
_Avoid_: environment, mode, setup type
