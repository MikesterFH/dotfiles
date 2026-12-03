# 0028: Nix deploys programs and configs on macOS, Linux and WSL

**Context:** Tools kept breaking after updates because mise, apt, Homebrew and runtime plugin downloads drift independently, and none of them can roll back. Client machines are always Windows with WSL; their names and git identities are unknown until install time. ADR 0001 made chezmoi the sole installer on every Target; ADR 0021 added a home-manager module for NixOS only; ADR 0027 kept nix-darwin away from packages and dotfiles.

**Decision:**
- macOS, Linux and WSL get programs and configs from home-manager (`homeManagerModules.default`), pinned by one lockfile. The module renders the Target State with `chezmoi apply` at build time and links it, so `home/` and `.chezmoiignore` stay the single source; externals are pinned in Nix.
- Each machine runs `nix run github:MikesterFH/dotfiles#init`, which asks Profile and git identities and writes a private flake to `~/.config/dotfiles/` (`identity.nix` rewritten by `init --force`, `local.nix` never touched). The repo holds no host list and no identity.
- macOS: nix-darwin with home-manager and its `homebrew` module; GUI Applications are casks from the `brew = "cask:…"` fields (`darwinModules.mmbp`). Undeclared casks are uninstalled on switch.
- Client machines: NixOS-WSL with `nixosModules.wsl` (flakes, nix-ld, zsh, git); Ubuntu from the Store plus the Determinate Nix installer where custom distros are forbidden. The client's CA certificate and proxy go into `local.nix`.
- Native Windows is GUI-only: chezmoi installs the `kind = "gui"` Applications through winget and deploys the Windows-side configs. The CLI tools, psmux and mise are gone there (supersedes ADR 0005 and ADR 0017 for native Windows).
- DevPod support is removed.
- `~/.config/nvim` links into the clone (`dotfiles.sourceDir`), so lazy.nvim can still write `lazy-lock.json`; Neovim plugins and Mason stay as they are for now.

**Consequences:** One switch command per machine, with rollback over programs and configs together. ADR 0001 now holds only for native Windows. The chezmoi install path for macOS and Linux (Brewfile, apt list, mise scripts) still exists until the Nix setup has run on the Mac and a client WSL for a while; then it is removed. Darwin configurations are only evaluated in CI, never built, so a macOS-only render error first shows on the Mac. tmux plugins come read-only from nixpkgs; one that writes into its own directory would fail at runtime.
