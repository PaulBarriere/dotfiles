-- Keymaps are automatically loaded on the VeryLazy event

-- Trouve le pane agent voisin dans l'onglet (window) Rex courant
local function find_neighbor_agent_block()
  local self_block = vim.env.REX_BLOCK
  if not self_block or self_block == "" or vim.fn.executable("rex") ~= 1 then
    return nil, "REX_BLOCK absent (Neovim ne tourne pas dans un pane Rex)"
  end

  local out = vim.fn.system({ "rex", "session", "inspect", "--json" })
  if vim.v.shell_error ~= 0 then
    return nil, "Impossible d'inspecter la session Rex"
  end
  local ok, session = pcall(vim.json.decode, out)
  if not ok or type(session) ~= "table" then
    return nil, "Réponse JSON Rex invalide"
  end

  local candidates = {}
  for _, win in ipairs(session.windows or {}) do
    local blocks = {}
    local has_self = false
    for _, layer in ipairs(win.layers or {}) do
      for _, b in ipairs(layer.blocks or {}) do
        if b.block_id == self_block then
          has_self = true
        else
          table.insert(blocks, b.block_id)
        end
      end
    end
    if has_self then
      candidates = blocks
      break
    end
  end

  if #candidates == 0 then
    return nil, "Aucun pane voisin trouvé dans cet onglet Rex"
  end
  if #candidates == 1 then
    return candidates[1], nil
  end

  for _, bid in ipairs(candidates) do
    local pout = vim.fn.system({ "rex", "block", "call", "-b", bid, "process" })
    if vim.v.shell_error == 0 then
      local pok, proc = pcall(vim.json.decode, pout)
      local fg = pok and proc and proc.foreground or {}
      local sig = ((fg.argv0 or "") .. " " .. (fg.name or "") .. " " .. (fg.invoked_path or "")):lower()
      if sig:find("opencode", 1, true) or sig:find("gemini", 1, true) or sig:find("claude", 1, true) then
        return bid, nil
      end
    end
  end

  return candidates[1], nil
end

local function format_location_ref(with_range)
  local path = vim.api.nvim_buf_get_name(0)
  if path:match("^codediff://") then
    local ok_cd, cd = pcall(require, "codediff")
    local parsed = ok_cd and cd.parse_url and cd.parse_url(path) or nil
    path = parsed and parsed.path or path
  else
    path = vim.fn.fnamemodify(path, ":.")
  end
  if not path or path == "" then
    return nil
  end
  if not with_range then
    return "@" .. path
  end

  local mode = vim.fn.mode()
  local l1, l2
  if mode == "v" or mode == "V" or mode == "\22" then
    l1 = vim.fn.line("v")
    l2 = vim.fn.line(".")
    if l1 > l2 then
      l1, l2 = l2, l1
    end
    vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc>", true, false, true), "nx", false)
  else
    l1 = vim.fn.line(".")
    l2 = l1
  end

  return l1 == l2 and string.format("@%s:L%d", path, l1) or string.format("@%s:L%d-L%d", path, l1, l2)
end

local function rex_send_to_agent(text, submit)
  local block_id, err = find_neighbor_agent_block()
  if not block_id then
    vim.notify(err, vim.log.levels.WARN)
    return
  end
  local cmd = { "rex", "send", "-b", block_id }
  if submit then
    table.insert(cmd, "--submit")
  end
  vim.fn.system(cmd, text)
  if vim.v.shell_error ~= 0 then
    vim.notify("Échec de rex send vers " .. block_id, vim.log.levels.ERROR)
  else
    vim.notify((submit and "Envoyé à l'agent : " or "Inséré dans l'agent : ") .. text:gsub("\n.*", "…"))
  end
end

vim.keymap.set({ "n", "x" }, "<leader>al", function()
  local ref = format_location_ref(true)
  if ref then
    rex_send_to_agent(ref .. " ", false)
  end
end, { desc = "Rex: Insérer @fichier:lignes dans l'agent" })

vim.keymap.set({ "n", "x" }, "<leader>ac", function()
  local ref = format_location_ref(true)
  if not ref then
    return
  end
  vim.ui.input({ prompt = "Instruction (" .. ref .. ") > " }, function(input)
    if input and input ~= "" then
      rex_send_to_agent(ref .. " : " .. input, true)
    end
  end)
end, { desc = "Rex: Commenter @fichier:lignes vers l'agent" })
