# 0027: nix-darwin manages the Mac's Nix setup, its config lives in the dotfiles

**Context:** Nix on the Mac came from the official installer and was configured by hand: `/etc/nix/nix.conf` edited directly (flakes, the aarch64-linux builder for the saunaController repo), no garbage collection, so the store grew to 110 GB. A hand-written launchd job for GC would have been one more piece of unmanaged state. nix-darwin declares the same things (`nix.settings`, `nix.buildMachines`, `nix.gc`, `nix.optimise`, `programs.ssh.knownHosts`, Touch ID for sudo) and rolls them back as one generation. It was first set up in a standalone `~/.config/nix-darwin` repo with no remote.

**Decision:**
- The nix-darwin config lives in `nix/darwin/` (`flake.nix`, `flake.lock`, `configuration.nix`), its own flake with its own inputs (`nixpkgs-unstable`, `nix-darwin`). It is not an output of the root flake, so home-manager consumers of `homeManagerModules.default` (ADR 0021) don't fetch nix-darwin. It sits outside `home/`, so chezmoi never deploys it, and chezmoi still owns the dotfiles on the Mac.
- It is applied with `sudo darwin-rebuild switch --flake "path:$HOME/dotfiles/nix/darwin#MMBP"`. `path:` because Nix's libgit2 refuses this repo with `extensions.relativeworktrees` set.
- It manages only the system's Nix setup and a few system settings. It does not use home-manager or the `homebrew` module; packages and dotfiles stay with chezmoi, mise and the Brewfile.
- The saunaController linux-builder VM is only registered (`nix.buildMachines`, host key); `nix.linux-builder.enable` stays off because that repo starts the VM on demand (saunaController ADR 0027).
- CI evaluates the system derivation on Linux, so a removed or renamed option fails the PR without a macOS runner.

**Consequences:** Rebuilding the Mac's Nix setup is one command from the clone. nix-darwin owns `/etc/nix/nix.conf`, `/etc/nix/machines`, `/etc/zshrc`, `/etc/zshenv`, `/etc/bashrc`, `/etc/pam.d/sudo_local` and `/etc/ssh/ssh_known_hosts`; edits there are overwritten by the next switch. `.zshrc` skips the installer's `nix-daemon.sh` when nix-darwin set up the environment. `nix/darwin/flake.lock` is not part of the weekly `bump lockfiles` workflow; update it with `nix flake update --flake path:nix/darwin`. Only the host `MMBP` is defined; another Mac needs its own `darwinConfigurations` entry.

**Update (2026-12-03):** nix-darwin now also installs the Mac's GUI Applications as Homebrew casks (`nix/darwin/homebrew.nix`, from the `brew = "cask:…"` fields) and the dotfiles through home-manager. The root flake exports both as `darwinModules.mmbp` (plain files, still no nix-darwin input there). The Mac itself is set up by `nix run github:MikesterFH/dotfiles#init`, whose local flake imports that module; `nix/darwin/flake.nix` is now the CI reference consumer. The "no packages, no home-manager, no homebrew module" clause above is superseded.

Apply on the Mac with `sudo darwin-rebuild switch --flake "path:$HOME/.config/dotfiles#default"`; the `nix/darwin#MMBP` command above now targets the CI consumer and must not be used. Homebrew cleanup stays `none` until the chezmoi install path is removed.
