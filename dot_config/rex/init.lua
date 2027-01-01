-- ~/.config/rex/init.lua
-- Valider avec : rex config check
-- Recharger avec : rex config reload

local HOME = os.getenv("HOME") or "/home/paul"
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

-- 2. Popup flottant "Aide Config / Raccourcis" sur ~/dev-env (Ctrl+Shift+H)
rex.action{
  name = "toggle_dev_env",
  title = "Dev-Env: Toggle Assistant Config & Raccourcis",
  category = "Dev-Env",
  keywords = "help config nvim rex shortcuts dev-env",
  run = function(ctx, args)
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
  end,
}

-- 3. Liste des dépôts Linux & ouverture de session (nvim 65% + opencode 35%)
local function scan_linux_repos()
  local r = rex.exec({
    "sh", "-c",
    'for d in "$HOME"/* "$HOME"/*/repos/*; do [ -d "$d/.git" ] && printf "%s\n" "$d"; done',
  }, { timeout = 5 })
  local items = {}
  if r and r.ok then
    for line in r.stdout:gmatch("[^\r\n]+") do
      local name = line:match("([^/]+)$") or line
      local parent = line:match("/([^/]+)/repos/[^/]+$")
      local title = parent and (parent .. " / " .. name) or name
      table.insert(items, {
        id = line,
        title = title,
        subtitle = line,
        icon = "folder",
      })
    end
  end
  table.sort(items, function(a, b) return a.title < b.title end)
  return items
end

rex.action{
  name = "list_linux_repos",
  title = "HQ: Lister les dépôts du conteneur",
  category = "Tour de Contrôle",
  run = function(ctx, args)
    return { items = scan_linux_repos() }
  end,
}

rex.action{
  name = "open_repo_workspace",
  title = "HQ: Ouvrir ou rejoindre un dépôt…",
  category = "Tour de Contrôle",
  keywords = "repo project hq opencode nvim",
  args = { dir = "string?" },
  run = function(ctx, args)
    local dir = args and args.dir or nil
    if not dir then
      local items = scan_linux_repos()
      if #items == 0 then error("Aucun dépôt Git trouvé dans " .. HOME, 0) end
      local chosen = rex.ui.pick{
        title = "Ouvrir la session d'un projet ou dépôt",
        placeholder = "Filtrer…",
        items = items,
      }
      if not chosen then return end
      dir = chosen
    end

    local name = dir:match("([^/]+)$") or dir
    local parent = dir:match("/([^/]+)/repos/[^/]+$")
    local label = parent and (parent:gsub("%-hq$", "") .. "/" .. name) or name

    local target_sid = nil
    local reused = false
    local listed, err = rex.call("session.list", {})
    if err ~= nil then error(err, 0) end
    for _, s in ipairs(listed.sessions or {}) do
      if s.label == label then
        target_sid = s.session_id
        reused = true
        break
      end
    end

    if not target_sid then
      local created, cerr = rex.call("session.create", {
        label = label,
        initial_windows = {
          {
            window_label = "Workspace",
            layout = rex.layout.horizontal(0.65,
              rex.layout.block{
                flavor = SHELL_FLAVOR,
                options = { cwd = dir, command = { "nvim" } },
              },
              rex.layout.block{
                flavor = SHELL_FLAVOR,
                options = { cwd = dir, command = { "opencode" } },
              }
            ),
          },
        },
      })
      if cerr ~= nil then error(cerr, 0) end
      target_sid = created.session_id
    end

    -- Si Remote Control est activé sur l'appli Windows connectée, bascule l'affichage dessus !
    rex.exec({
      "sh", "-c",
      'cid=$(/usr/local/bin/rex client ls --json 2>/dev/null | grep -o "\"client_id\":\"[^\"]*\"" | head -n 1 | cut -d\" -f4); [ -n "$cid" ] && /usr/local/bin/rex -C "$cid" do session.select session_id="$1" >/dev/null 2>&1 || true',
      "_", target_sid,
    }, { timeout = 5 })

    return { session_id = target_sid, label = label, reused = reused }
  end,
}
