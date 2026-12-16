# 0030: Project tools come from flake dev shells, loaded by direnv

**Context:** On Nix hosts (ADR 0028) the Applications are the tools every machine of a Profile needs. Toolchains a single project needs (a Rust or .NET version, a database client) had no place: mise is gone there, and adding them to `applications.toml` would install them everywhere and tie every project to one version.

**Decision:**
- A project declares its tools in its own `flake.nix` (`devShells.default`); `direnv` loads it on `cd` through an `.envrc` with `use flake`.
- `direnv` is an Application without a mise, brew, apt or winget entry, so only Nix hosts get it. The module enables `programs.direnv` with nix-direnv, which caches the shell and protects it from garbage collection. `.bashrc` and `.zshrc` hook direnv themselves, like starship and zoxide.
- `nix flake init -t github:MikesterFH/dotfiles` writes a starting `flake.nix` and `.envrc` (`nix/templates/devshell/`).

**Consequences:** Three places for a tool: `applications.toml` for every machine, `~/.config/dotfiles/local.nix` for one machine, the project's dev shell for one project. Each project carries its own `flake.lock` and is updated on its own. `.direnv/` belongs in the project's `.gitignore`. A repo that must not carry Nix files (a client's) can keep `flake.nix` and `.envrc` untracked through `.git/info/exclude`, with `use flake "path:$PWD"` in `.envrc`, since a git flake only sees tracked files.
