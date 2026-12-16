-- session-dirs.lua: remember the last directory used in each session (by
-- label) and start new sessions with that label there.
--
-- Run with:  rex do ~/.config/rex/session-dirs.lua --all
-- (kept alive by ~/Library/LaunchAgents/ar.fausto.rex-session-dirs.plist)
--
-- Purely event driven, no polling:
-- * Each terminal's cwd is tracked in memory from terminal.process_changed
--   (any command you run, e.g. nvim/ls/an agent) and terminal.pwd_changed
--   (shells that report OSC 7).
-- * The session's "current" dir is the cwd of the focused pane in its active
--   tab, followed via session_view_changed.
-- * When a pane closes or the session exits (block_closed /
--   session_destroyed) that dir is written to disk under the session's label.
-- * When a session is created with, or renamed to, a label that has a stored
--   directory, and it is still pristine (one terminal, an idle shell in
--   $HOME), that shell is cd'd there. New tabs/splits inherit the cwd of the
--   focused terminal, so the whole session follows.

local TERMINAL = "com.superlogical.terminal"
local HOME = os.getenv("HOME") or ""
local STATE_DIR = (os.getenv("XDG_STATE_HOME") or (HOME .. "/.local/state")) .. "/rex"
local STORE = STATE_DIR .. "/session-dirs.json"

local SHELLS = { zsh = true, ["-zsh"] = true, bash = true, ["-bash"] = true, fish = true, ["-fish"] = true, sh = true, nu = true }

-- store ---------------------------------------------------------------------

local dirs = {}
do
  local f = io.open(STORE, "r")
  if f then
    dirs = rex.json.decode(f:read("*a")) or {}
    f:close()
  end
end

local function save()
  rex.exec{ "mkdir", "-p", STATE_DIR }
  local tmp = STORE .. ".tmp"
  local f = io.open(tmp, "w")
  if not f then return end
  f:write(rex.json.encode(dirs, { indent = true }))
  f:close()
  os.rename(tmp, STORE)
end

local function remember(label, dir)
  if not label or label == "" or not dir or dir == "" then return end
  if dir == HOME or dir == "/" then return end
  if dirs[label] == dir then return end
  dirs[label] = dir
  save()
end

-- helpers -------------------------------------------------------------------

local function file_url_path(u)
  if not u then return nil end
  local p = u:match("^file://[^/]*(/.*)$") or u
  return (p:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end))
end

-- `rex do --all` hears every session's events, but calls into a session need
-- the connection attached to it first.
local attached = {}
local function view_of(session_id)
  if not attached[session_id] then
    rex.call("session.attach", { session_id = session_id })
    attached[session_id] = true
  end
  return rex.session.view{ session_id = session_id }
end

local function term(session_id, method, args)
  args.session_id = session_id
  return rex.block.call(TERMINAL, method, args)
end

local function block_cwd(session_id, block_id)
  local r = term(session_id, "pwd", { block_id = block_id })
  if r and r.pwd and r.pwd ~= "" then return file_url_path(r.pwd) end
  local p = term(session_id, "process", { block_id = block_id })
  if p and p.foreground and p.foreground.cwd then return p.foreground.cwd end
  return nil
end

local function is_dir(path)
  local r = rex.exec{ "test", "-d", path }
  return r ~= nil and r.ok == true
end

local function terminal_blocks(view)
  local out = {}
  for _, w in ipairs(view.windows or {}) do
    for _, l in ipairs(w.layers or {}) do
      for _, b in ipairs(l.blocks or {}) do
        if b.creator_name == TERMINAL then out[#out + 1] = b.block_id end
      end
    end
  end
  return out
end

local function focused_block(view)
  for _, w in ipairs(view.windows or {}) do
    if w.window_id == view.active_window_id then return w.focused_block_id end
  end
end

local function shq(s) return "'" .. s:gsub("'", "'\\''") .. "'" end

-- in-memory tracking ----------------------------------------------------------

local sessions = {} -- session_id -> { label, focused, cwd = { [block_id] = dir } }
local pending = {}  -- session_id -> true while a restore may still happen

local function state(session_id)
  local s = sessions[session_id]
  if not s then
    s = { cwd = {} }
    sessions[session_id] = s
  end
  return s
end

-- last = the focused pane's dir, kept even after that pane/tab closes, so it's
-- still known when the session_destroyed event finally arrives
local refresh

local function update_last(session_id)
  local s = sessions[session_id]
  local d = s and s.focused and s.cwd[s.focused]
  if d then s.last = d end
end

local function set_cwd(session_id, block_id, dir)
  if not (session_id and block_id and dir) or pending[session_id] then return end
  local s = state(session_id)
  s.cwd[block_id] = dir
  if not s.focused then refresh(session_id) end
  if not s.focused then s.last = dir end
  update_last(session_id)
end

-- refresh label + focused pane from the session's view
function refresh(session_id)
  local v = view_of(session_id)
  if not v then return end
  local s = state(session_id)
  s.label = v.label
  s.focused = focused_block(v)
  if s.focused and not s.cwd[s.focused] and not pending[session_id] then
    s.cwd[s.focused] = block_cwd(session_id, s.focused)
  end
  update_last(session_id)
end

-- restore -------------------------------------------------------------------

-- cd the session's only terminal into the stored dir if it's still pristine.
-- Returns true when done (or when there's nothing to do), false to retry.
local function try_restore(session_id, label)
  local dir = dirs[label]
  if not dir then return true end
  if not is_dir(dir) then return true end
  local view = view_of(session_id)
  if not view then return false end
  local blocks = terminal_blocks(view)
  if #blocks ~= 1 then return #blocks > 1 end
  local p = term(session_id, "process", { block_id = blocks[1] })
  local fg = p and p.foreground
  if not (fg and fg.cwd) then return false end -- shell not up yet
  if not SHELLS[fg.name or ""] and not SHELLS[fg.argv0 or ""] then return true end
  if fg.cwd == dir then return true end
  if fg.cwd ~= HOME then return true end -- user already went somewhere
  term(session_id, "write", {
    block_id = blocks[1],
    data = " cd -- " .. shq(dir) .. " && clear\r",
  })
  return true
end

local function schedule_restore(session_id, label)
  if not dirs[label] then return end
  pending[session_id] = true
  local tries = 0
  local t
  t = rex.every(0.3, function()
    tries = tries + 1
    if try_restore(session_id, label) or tries > 20 then
      t:cancel()
      pending[session_id] = nil
      sessions[session_id] = nil -- re-read fresh state after the cd
      refresh(session_id)
    end
  end)
end

-- events --------------------------------------------------------------------

rex.on("session_created", function(ctx, ev)
  local s = ev.session or (ev.payload and ev.payload.session) or {}
  if s.session_id then
    state(s.session_id).label = s.label
    schedule_restore(s.session_id, s.label)
  end
end)

rex.on("session_label_changed", function(ctx, ev)
  state(ctx.session_id).label = ev.label
  schedule_restore(ctx.session_id, ev.label)
end)

rex.on("session_view_changed", function(ctx, ev)
  refresh(ctx.session_id)
end)

rex.on("block_closed", function(ctx, ev)
  local s = sessions[ctx.session_id]
  if not s then return end
  remember(s.label, s.last) -- a pane exited: persist the session's dir
  if ev.block_id then s.cwd[ev.block_id] = nil end
end)

rex.on("terminal.process_changed", function(ctx, ev)
  set_cwd(ctx.session_id, ctx.block_id, ev.foreground and ev.foreground.cwd)
end)

rex.on("terminal.pwd_changed", function(ctx, ev)
  set_cwd(ctx.session_id, ctx.block_id, file_url_path(ev.pwd))
end)

-- the session exited: persist its last dir
rex.on("session_destroyed", function(ctx, ev)
  local id = ctx.session_id or ev.session_id
  local s = id and sessions[id]
  if s then remember(s.label, s.last) end
  if id then
    sessions[id] = nil
    attached[id] = nil
    pending[id] = nil
  end
end)

-- seed state for sessions that already exist (one-off, at startup)
local list = rex.call("session.list")
for _, s in ipairs((list and list.sessions) or {}) do refresh(s.session_id) end
