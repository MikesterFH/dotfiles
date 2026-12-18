# 0031: WezTerm without a background mux server

**Context:** WezTerm started through the `persistent` unix domain (`default_gui_startup_args = { "connect", "persistent" }`), so every launch spawned a `wezterm-mux-server` that kept running in the background after the last window closed. On Windows, day-to-day work happens in WSL (ADR 0022), where tmux already keeps sessions alive. That left two multiplexers doing the same job, with a second process holding WSL shells alive, and a mux server that only knows the local domain (the reason ADR 0022 launches `wsl.exe` as a local program).

**Decision:**
- WezTerm sets no `unix_domains` and no `default_gui_startup_args`. The GUI keeps its tabs and panes in its own process; no `wezterm-mux-server` is started.
- Sessions that should outlive the window live in tmux (psmux on native Windows, ADR 0005).
- WSL tabs stay a local `wsl.exe` program as in ADR 0022: it already works, and `mappings/split.lua` relies on it to open splits in the pane's directory.

**Consequences:** closing WezTerm ends its panes and the shells in them; restoring a layout is tmux's job. Updates ADR 0022's context, which assumed the mux server.
