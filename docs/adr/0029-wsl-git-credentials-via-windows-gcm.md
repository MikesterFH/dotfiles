# 0029: WSL git credentials via the Windows Git Credential Manager

**Context:** Development on Windows machines happens in WSL (ADR 0022), against HTTPS remotes on Azure DevOps and GitHub that sign in through Entra ID. Until now the credential helper was set by hand in an unmanaged `~/.gitconfig` per machine, pointing at a hard-coded GCM path that differs between a machine-wide and a per-user install of Git for Windows. The alternatives (GCM inside Linux with device-code login and its own secret store, or SSH remotes) bypass the Windows account broker that company access policies expect, and need their own setup per distribution.

**Decision:**
- `.chezmoi.toml.tmpl` detects WSL (`wsl` data, from the kernel release; never for `devpod`) instead of prompting for it. WSL stays the Linux Target; this flag is used only for credential forwarding.
- The Windows Target's git config sets `credential.helper = manager` (Git for Windows' GCM, already installed with the `git` Bootstrap Package). On WSL it points at `~/.config/git/credential-manager-wsl`, a wrapper that finds the host's GCM at run time (Program Files, then `%LOCALAPPDATA%\Programs`) and forwards to it. Both reset inherited helpers first and set `azreposCredentialType = oauth` plus `useHttpPath` for `dev.azure.com`.
- On WSL, `run_after_install-git-credential-manager-wsl.sh` installs Git for Windows on the host through `winget.exe` when the wrapper finds no GCM. Failure only warns.

**Consequences:** WSL and Windows share one login and the Windows Credential Manager; a new machine needs no hand-written `~/.gitconfig`. Windows keeps Git for Windows installed even when all repos live in WSL. Machines applying this need `chezmoi init` once for the new `wsl` data. The Nix module renders `wsl = false` and gets no forwarding (NixOS-WSL would need the wrapper deployed too). Narrows CONTEXT.md's "WSL gets no separate handling" to this one exception.
