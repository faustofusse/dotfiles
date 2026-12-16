-- Rex configuration. Reload with `rex config reload`.

local TERMINAL = "com.superlogical.terminal"

-- Best guess at a terminal block's working directory: what the shell
-- reported (OSC 7), else the foreground process's cwd, else its ancestors'.
-- OSC 7 reports a file://host/path URL; turn it into a plain, decoded path.
local function url_to_path(s)
  local path = s:match("^file://[^/]*(/.*)$") or s
  return (path:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

local function block_cwd(block_id)
  local r = rex.block.call(TERMINAL, "pwd", { block_id = block_id })
  if r and r.pwd and r.pwd ~= "" then return url_to_path(r.pwd) end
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

-- Git panel: split a pane on top of the focused one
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

-- Read a terminal's screen + scrollback as text. Only the tail matters, so for
-- huge scrollbacks keep just the last two chunks (so a URL split across a
-- chunk boundary is still whole).
local function block_text(block_id)
  local MAX = 983040
  local r, err = rex.block.call(TERMINAL, "format",
    { block_id = block_id, format = "text", trim = true, unwrap = true, max_bytes = MAX })
  if not r then return nil, err end
  local prev, cur, offset = "", r.content or "", #(r.content or "")
  local id = r.id
  while id do
    local b, berr = rex.block.call(TERMINAL, "blob_read", { block_id = block_id, id = id, offset = offset })
    if not b then return nil, berr end
    local chunk = b.content or b.data or ""
    if chunk == "" then break end
    prev, cur = cur, chunk
    offset = offset + #chunk
    if b.eof or (b.id == nil and b.eof == nil) then break end
    id = b.id or id
  end
  return prev .. cur
end

-- Trim trailing punctuation (and unbalanced closing brackets) off a URL.
local function trim_url(u)
  while true do
    local c = u:sub(-1)
    if c:match("[%.,;:!%?'\"]") then
      u = u:sub(1, -2)
    elseif c == ")" and select(2, u:gsub("%(", "")) < select(2, u:gsub("%)", "")) then
      u = u:sub(1, -2)
    elseif c == "]" and select(2, u:gsub("%[", "")) < select(2, u:gsub("%]", "")) then
      u = u:sub(1, -2)
    else
      return u
    end
  end
end

-- Every http(s) URL in the text, newest first, without duplicates.
local function all_urls(text)
  local found = {}
  for u in text:gmatch("https?://[%w%-%._~:/%?#%[%]@!%$&'%(%)%*%+,;=%%]+") do
    found[#found + 1] = trim_url(u)
  end
  local out, seen = {}, {}
  for i = #found, 1, -1 do
    local u = found[i]
    if not seen[u] then
      seen[u] = true
      out[#out + 1] = u
    end
  end
  return out
end

local function focused_urls(ctx)
  if not ctx.block_id then error("no focused terminal", 0) end
  local text, err = block_text(ctx.block_id)
  if not text then error(err or "could not read terminal", 0) end
  local urls = all_urls(text)
  if #urls == 0 then error("no link found in this terminal", 0) end
  return urls
end

local TERMINAL_BROWSER = (os.getenv("HOME") or "") .. "/.local/bin/terminal-browser"

-- Split the focused pane (right when wide, below when tall) and run a shell
-- script in the new pane. Extra args become "$@" so nothing needs quoting.
-- Runs through a login shell with the nix profiles prepended to PATH (fzf).
local function split_with_script(ctx, label, script, args)
  local shell = os.getenv("SHELL") or "/bin/zsh"
  local home = os.getenv("HOME") or ""
  script = 'PATH="' .. home .. '/.local/bin:' .. home .. '/.nix-profile/bin:/etc/profiles/per-user/'
    .. (os.getenv("USER") or "") .. '/bin:/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:$PATH"\n' .. script
  local cmd = { shell, "-lc", script, label }
  for _, a in ipairs(args or {}) do cmd[#cmd + 1] = a end
  local wide = block_is_wide(ctx.block_id)
  local _, err = rex.session.new_split{
    anchor_id = ctx.block_id,
    direction = wide and "horizontal" or "vertical",
    side      = "after", -- right / below
    ratio     = 0.5,
    focus     = true,
    layout    = {
      block = {
        flavor  = TERMINAL .. ".shell",
        label   = label,
        options = { command = cmd, shell = "none", cwd = block_cwd(ctx.block_id) or os.getenv("HOME") },
      },
    },
  }
  if err ~= nil then error(err, 0) end
end

-- Open the last link the focused terminal printed in terminal-browser, in a split.
rex.action{
  name     = "open_last_link",
  title    = "Open Last Link in Terminal Browser",
  keywords = "url link browser open terminal-browser",
  run      = function(ctx, args)
    local url = focused_urls(ctx)[1]
    split_with_script(ctx, "browser", 'exec "$1" open "$2"', { TERMINAL_BROWSER, url })
  end,
}

rex.bind("cmd+shift+u", "open_last_link")

-- Search every link the focused terminal printed (newest first) in the
-- command palette (rex.ui.pick) and open the pick in terminal-browser in a split.
-- Servers older than rex.ui (API revision 17) get an fzf pane instead.
rex.action{
  name     = "search_links",
  title    = "Search Links in Terminal",
  keywords = "url link search find browser terminal-browser",
  run      = function(ctx, args)
    local urls = focused_urls(ctx)

    if rex.ui and rex.ui.pick then
      local items = {}
      for i, u in ipairs(urls) do
        if i > 2000 then break end
        local host = u:match("^https?://([^/%?#]+)")
        items[#items + 1] = { id = u, title = u:gsub("^https?://", ""), detail = host, icon = "link" }
      end
      local url, why = rex.ui.pick{
        title       = "Open link in Terminal Browser",
        placeholder = "Filter links",
        items       = items,
      }
      if url then
        return split_with_script(ctx, "browser", 'exec "$1" open "$2"', { TERMINAL_BROWSER, url })
      end
      if why ~= "unsupported" and why ~= "no_client" then return end
    end

    local script = [[
tb="$1"; shift
url=$(printf '%s\n' "$@" | fzf --layout=reverse --tiebreak=index --prompt='link> ') || exit 0
exec "$tb" open "$url"
]]
    local a = { TERMINAL_BROWSER }
    for _, u in ipairs(urls) do a[#a + 1] = u end
    split_with_script(ctx, "links", script, a)
  end,
}

rex.bind("cmd+shift+y", "search_links")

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


require("plannotator.annotate").setup{}
