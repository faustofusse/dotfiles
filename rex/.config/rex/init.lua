-- Rex configuration. Reload with `rex config reload`.

local TERMINAL = "com.superlogical.terminal"

-- Best guess at a terminal block's working directory: what the shell
-- reported (OSC 7), else the foreground process's cwd, else its ancestors'.
local function block_cwd(block_id)
  local r = rex.block.call(TERMINAL, "pwd", { block_id = block_id })
  if r and r.pwd and r.pwd ~= "" then return r.pwd end
  local p = rex.block.call(TERMINAL, "process", { block_id = block_id })
  if p then
    if p.foreground and p.foreground.cwd then return p.foreground.cwd end
    for _, a in ipairs(p.ancestors or {}) do
      if a.cwd then return a.cwd end
    end
  end
  return nil
end

-- True when the block is wider than it is tall, in pixels (cells aren't square).
local function block_is_wide(block_id)
  local s = block_id and rex.block.call(TERMINAL, "size", { block_id = block_id })
  if not (s and s.columns and s.rows) then return false end
  local w = s.columns * (s.cell_width_px or 1)
  local h = s.rows * (s.cell_height_px or 2)
  return w > h
end

-- Port of herdr's git-panel.sh: split a pane on top of the focused one
-- running Neovim + Fugitive (:Git) in that pane's directory.
rex.action{
  name     = "git_panel",
  title    = "Git Panel (nvim + fugitive)",
  keywords = "git fugitive nvim",
  run      = function(ctx, args)
    local cwd = ctx.block_id and block_cwd(ctx.block_id)

    -- The shell starts in $HOME so direnv/nix develop doesn't run for the
    -- project; nvim itself cd's into the project dir.
    -- Run through an interactive login shell so nix-profile's nvim is on PATH; args are
    -- passed via "$@" so no shell quoting is needed.
    local shell = os.getenv("SHELL") or "/bin/zsh"
    local cmd = { shell, "-lic", 'exec nvim "$@"', "nvim" }
    if cwd then
      table.insert(cmd, "-c")
      table.insert(cmd, "cd " .. cwd:gsub("([ %%#\\])", "\\%1"))
    end
    for _, a in ipairs({ "-c", "Git", "-c", "only" }) do
      table.insert(cmd, a)
    end

    -- Wide pane: open on the right; tall pane: open on top.
    local wide = block_is_wide(ctx.block_id)

    local _, err = rex.session.new_split{
      anchor_id = ctx.block_id,
      direction = wide and "horizontal" or "vertical",
      side      = wide and "after" or "before", -- right / on top
      ratio     = wide and 0.4 or 0.6, -- ratio is the "before" part's share; git panel gets 60%
      focus     = true,
      layout    = {
        block = {
          flavor  = TERMINAL .. ".shell",
          label   = "git",
          options = { command = cmd, shell = "none", cwd = os.getenv("HOME") },
        },
      },
    }
    if err ~= nil then error(err, 0) end
  end,
}

rex.bind("cmd+i", "git_panel")

-- Show/hide the activity panel in the sidebar.
rex.bind("cmd+o", "client.sidebar.activity.toggle")

-- tmux-style prefix: ctrl+a then h/j/k/l moves focus between panes.
rex.bind("ctrl+a>h", "pane.focus", { direction = "left" })
rex.bind("ctrl+a>j", "pane.focus", { direction = "down" })
rex.bind("ctrl+a>k", "pane.focus", { direction = "up" })
rex.bind("ctrl+a>l", "pane.focus", { direction = "right" })
-- cmd+shift+h/j/k/l moves focus between panes without the prefix.
rex.bind("cmd+shift+h", "pane.focus", { direction = "left" })
rex.bind("cmd+shift+j", "pane.focus", { direction = "down" })
rex.bind("cmd+shift+k", "pane.focus", { direction = "up" })
rex.bind("cmd+shift+l", "pane.focus", { direction = "right" })

-- ctrl+a then n/p cycles to the next/previous tab.
rex.bind("ctrl+a>n", "client.tab.next")
rex.bind("ctrl+a>p", "client.tab.previous")
-- ctrl+a then s opens the session switcher.
rex.bind("ctrl+a>s", "session.switch")
-- Press ctrl+a twice to send a literal ctrl+a (beginning of line) to the terminal.
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })
