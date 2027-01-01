-- Autocmds are automatically loaded on the VeryLazy event

local augroup = vim.api.nvim_create_augroup("paul_agent_sync", { clear = true })

-- Recharge en direct (< 200ms) les buffers propres quand un agent écrit sur disque
vim.api.nvim_create_autocmd({ "FocusGained", "BufEnter", "CursorHold", "CursorHoldI", "TermClose", "TermLeave" }, {
  group = augroup,
  callback = function()
    if vim.o.buftype ~= "nofile" and vim.fn.mode() ~= "c" then
      vim.cmd("silent! checktime")
    end
  end,
})

-- Notification discrète quand un buffer ouvert a été mis à jour par l'agent
vim.api.nvim_create_autocmd("FileChangedShellPost", {
  group = augroup,
  callback = function(ev)
    vim.notify("Rechargé depuis le disque : " .. vim.fn.fnamemodify(ev.file, ":."), vim.log.levels.INFO)
  end,
})
