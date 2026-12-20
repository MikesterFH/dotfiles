# TUIOS (trial)

TUIOS runs next to tmux on the `dev` and `dev-server` Profiles (issue #64).
tmux stays as it is; whether TUIOS replaces it gets its own ADR after the
trial. This README stays in the Source Dir (`**/README.md` is ignored), only
`config.toml` is deployed. Shortcuts: `~/.config/cheatsheet/tuios.txt`.

## Manual steps, once per machine

Both write outside the Target State, so neither chezmoi nor Nix runs them.

- **Daemon as a user service** (systemd on Linux/WSL, launchd on macOS):
  `tuios daemon install-service`; check with `tuios daemon service-status`,
  remove with `tuios daemon uninstall-service`. Sessions then survive closing
  WezTerm, a dropped SSH connection and, with `tuios resurrect`, a reboot
  (layout, folders, scrollback; not the running programs). The unit names the
  binary it was installed from: rerun after a Nix update if
  `service-status` reports an old binary.
- **Agent hooks for the inbox** (`leader i`): `tuios integration install
  claude-code codex opencode`; check with `tuios integration status`. It
  edits `~/.claude/settings.json`, Codex's `hooks.json` and an opencode
  plugin, which these dotfiles do not manage. Without the hooks TUIOS still
  guesses agent state from the screen (`daemon.agent_autodetect`).

## Built in, nothing to configure

- Agents in a fresh worktree: `leader U`, or `tuios worktree new`,
  `tuios fan <n> <prompt>`.
- Mermaid: `tuios mermaid FILE` draws the diagrams of a Markdown or `.mmd`
  file in the pane.
- Images (yazi previews) pass through to WezTerm via the Kitty graphics
  protocol (`appearance.kitty_placeholders = auto`).

## Trial findings

Go on issue #64: inbox use, persistence vs. resurrect/continuum, key
conflicts left, whether agents inside agentbox sandboxes show up.
