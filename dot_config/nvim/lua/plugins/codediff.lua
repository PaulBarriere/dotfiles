return {
  {
    "esmuellert/codediff.nvim",
    build = "bash ./build.sh",
    cmd = "CodeDiff",
    keys = {
      { "<leader>gd", "<cmd>CodeDiff<cr>", desc = "CodeDiff (Revue PR locale)" },
      { "<leader>gD", "<cmd>CodeDiff --staged<cr>", desc = "CodeDiff (Staged uniquement)" },
      { "<leader>gm", "<cmd>CodeDiff main...<cr>", desc = "CodeDiff (Branche vs main)" },
      { "<leader>gf", "<cmd>CodeDiff file HEAD<cr>", desc = "CodeDiff (Fichier courant vs HEAD)" },
    },
    opts = {
      diff = {
        layout = "side-by-side",
        compute_moves = true,
        cycle_hunks_across_files = true,
      },
      explorer = {
        width = 36,
        view_mode = "tree",
        auto_refresh = true,
        focus_on_select = true,
        line_stats = {
          enabled = true,
          count_untracked = true,
        },
      },
    },
  },
}
