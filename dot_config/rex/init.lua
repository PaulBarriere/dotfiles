-- ~/.config/rex/init.lua
-- Valider avec : rex config check
-- Recharger avec : rex config reload

local HOME = os.getenv("HOME") or "/home/paul"
local TERMINAL = "com.superlogical.terminal"
local SHELL_FLAVOR = "com.superlogical.terminal.shell"
local DEV_ENV_DIR = HOME .. "/dev-env"
local DEV_ENV_LABEL = "dev-env-assistant"

-- 1. Règles de reprise automatique
rex.set("resume.trust.nvim_session", {
  command = { "nvim", "-S", rex.match.under("~/.local/state/nvim/sessions") },
})

rex.set("resume.trust.lazygit", {
  command = { "lazygit" },
  dir = { "~" },
  detect = true,
})

-- Résout une session valide sur ce serveur Linux (même si le client Windows envoie un ID local)
local function resolve_linux_session(ctx, args)
  local candidate = (args and args.hint_session_id) or ctx.session_id
  local listed, lerr = rex.call("session.list", {})
  if lerr ~= nil then error(lerr, 0) end
  local sessions = listed.sessions or {}
  if #sessions == 0 then
    error("Aucune session ouverte sur work_edf", 0)
  end
  if candidate then
    for _, s in ipairs(sessions) do
      if s.session_id == candidate then
        return candidate, (args and args.hint_block_id) or ctx.block_id
      end
    end
  end
  -- Repli : session où le client Windows (app) est connecté, sinon la première
  for _, s in ipairs(sessions) do
    local v = rex.session.view{ session_id = s.session_id }
    if v and v.clients then
      for _, c in ipairs(v.clients) do
        if c.info and c.info.kind == "app" and c.connection_state == "connected" then
          return s.session_id, nil
        end
      end
    end
  end
  return sessions[1].session_id, nil
end

-- 2. Popup flottant "Aide Config / Raccourcis" sur ~/dev-env
local function run_toggle_dev_env(ctx, args)
  local sid, bid = resolve_linux_session(ctx, args)
  local view, err = rex.session.view{ session_id = sid }
  if err ~= nil then error(err, 0) end

  local active_win = nil
  for _, w in ipairs(view.windows or {}) do
    if w.window_id == view.active_window_id then
      active_win = w
      break
    end
  end
  if not active_win then
    error("Aucune fenêtre active dans cette session", 0)
  end

  local focused_id = bid or active_win.focused_block_id

  for _, layer in ipairs(active_win.layers or {}) do
    if layer.kind ~= "tiled" then
      for _, b in ipairs(layer.blocks or {}) do
        if b.label == DEV_ENV_LABEL then
          if layer.state == "minimized" then
            local _, serr = rex.session.set_layer_state{
              session_id = sid,
              layer_id = layer.layer_id,
              state = "normal",
              focus = true,
            }
            if serr ~= nil then error(serr, 0) end
            return { state = "shown", layer_id = layer.layer_id }
          elseif focused_id == b.block_id then
            local _, serr = rex.session.set_layer_state{
              session_id = sid,
              layer_id = layer.layer_id,
              state = "minimized",
            }
            if serr ~= nil then error(serr, 0) end
            return { state = "minimized", layer_id = layer.layer_id }
          else
            local _, serr = rex.session.set_layer_state{
              session_id = sid,
              layer_id = layer.layer_id,
              state = "normal",
              focus = true,
            }
            if serr ~= nil then error(serr, 0) end
            return { state = "focused", layer_id = layer.layer_id }
          end
        end
      end
    end
  end

  local created, cerr = rex.session.new_layer{
    session_id = sid,
    window_id = active_win.window_id,
    bounds = { 0.12, 0.08, 0.76, 0.84 },
    focus = true,
    layout = rex.layout.block{
      flavor = SHELL_FLAVOR,
      options = {
        cwd = DEV_ENV_DIR,
        command = { "opencode" },
      },
    },
  }
  if cerr ~= nil then error(cerr, 0) end

  if created.block_ids and created.block_ids[1] then
    rex.session.set_block_label{
      session_id = sid,
      block_id = created.block_ids[1],
      label = DEV_ENV_LABEL,
    }
  end

  return { state = "created", layer_id = created.layer_id }
end

rex.action{
  name = "toggle_dev_env",
  title = "Dev-Env: Toggle Assistant Config & Raccourcis",
  category = "Dev-Env",
  keywords = "help config nvim rex shortcuts dev-env",
  run = function(ctx, args)
    return run_toggle_dev_env(ctx, args)
  end,
}

-- 3. Palette interactive pour ouvrir/rejoindre la session d'un projet/repo
local function scan_linux_dirs(block_id)
  local items = {}
  local seen = {}
  local function add_dir(path)
    if seen[path] then return end
    seen[path] = true
    local name = path:match("([^/]+)$") or path
    table.insert(items, { id = path, title = name, subtitle = path, icon = "folder" })
  end

  local res = rex.block.call(TERMINAL, "list_dir", { block_id = block_id, path = HOME })
  if res and res.entries then
    for _, e in ipairs(res.entries) do
      if e.name and e.name:sub(1, 1) ~= "." and e.name ~= "keepass" and e.name ~= "go" then
        local full = HOME .. "/" .. e.name
        add_dir(full)
        local sub = rex.block.call(TERMINAL, "list_dir", { block_id = block_id, path = full .. "/repos" })
        if sub and sub.entries then
          for _, se in ipairs(sub.entries) do
            if se.name and se.name:sub(1, 1) ~= "." then
              add_dir(full .. "/repos/" .. se.name)
            end
          end
        end
      end
    end
  end
  table.sort(items, function(a, b) return a.title < b.title end)
  return items
end

rex.action{
  name = "open_repo_workspace",
  title = "HQ: Ouvrir ou rejoindre un dépôt…",
  category = "Tour de Contrôle",
  keywords = "repo project hq opencode nvim",
  run = function(ctx, args)
    local sid, bid = resolve_linux_session(ctx, args)
    if not bid then
      local v = rex.session.view{ session_id = sid }
      if v and v.windows and v.windows[1] then
        bid = v.windows[1].focused_block_id
      end
    end
    local dir = args and args.dir or nil
    if not dir then
      local items = scan_linux_dirs(bid)
      if #items == 0 then
        error("Aucun dossier trouvé dans /home/paul", 0)
      end
      local chosen, why = rex.ui.pick{
        title = "Ouvrir la session d'un projet ou dépôt",
        placeholder = "Filtrer…",
        items = items,
      }
      if not chosen then
        if why == "cancelled" then return end
        error("Sélection annulée : " .. tostring(why), 0)
      end
      dir = chosen
    end

    local label = dir:match("([^/]+)$") or dir
    local listed, err = rex.call("session.list", {})
    if err ~= nil then error(err, 0) end
    for _, s in ipairs(listed.sessions or {}) do
      if s.label == label then
        return { session_id = s.session_id, reused = true }
      end
    end

    local created, cerr = rex.call("session.create", {
      label = label,
      window_label = "Workspace",
      layout = rex.layout.horizontal(0.62,
        rex.layout.block{
          flavor = SHELL_FLAVOR,
          options = { cwd = dir, command = { "nvim" } },
        },
        rex.layout.block{
          flavor = SHELL_FLAVOR,
          options = { cwd = dir, command = { "opencode" } },
        }
      ),
    })
    if cerr ~= nil then error(cerr, 0) end
    return { session_id = created.session_id, reused = false }
  end,
}
