--
-- ai code
--

-- opencode v2 removed the TUI `--port` flag; plain `opencode` attaches to the
-- background service (registered in ~/.local/state/opencode/service.json),
-- which opencode.nvim v2 discovers automatically
local opencode_cmd = "opencode --continue"

---@type snacks.terminal.Opts
local snacks_terminal_opts = {
  count = 100, -- unique id to avoid collision with <ctrl-/> terminal in fzf picker
  win = {
    position = "right",
    width = 0.4,
    enter = false,
  },
}

local target_scroll = function(up)
  local cur = vim.api.nvim_get_current_win()
  -- only consider windows in the current tabpage (excludes statusline/floats/other tabs)
  local wins = vim.api.nvim_tabpage_list_wins(0)
  if #wins < 2 then
    return
  end
  -- pick the sibling window sharing an edge with the current one; fall back to
  -- the closest window under the cursor for robustness when many windows exist
  local target
  local best_dist = math.huge
  for _, win in ipairs(wins) do
    if win ~= cur and vim.api.nvim_win_get_config(win).relative == "" then
      local cpos = vim.api.nvim_win_get_position(cur)
      local tpos = vim.api.nvim_win_get_position(win)
      local dist = math.abs(cpos[1] - tpos[1]) + math.abs(cpos[2] - tpos[2])
      if dist < best_dist then
        best_dist = dist
        target = win
      end
    end
  end
  if not target then
    return
  end
  vim.api.nvim_set_current_win(target)
  local ctrl = up and 0x15 or 0x04 -- <c-d> (half page down) or <c-u> (half page up)
  vim.cmd("normal! " .. vim.fn.nr2char(ctrl))
  vim.api.nvim_set_current_win(cur)
end

local function opencode_terminal_buf()
  for _, term in ipairs(Snacks.terminal.list()) do
    if vim.bo[term.buf].filetype == "snacks_terminal" then
      local info = vim.b[term.buf].snacks_terminal
      if info and info.cmd == opencode_cmd then
        return term.buf
      end
    end
  end
end

local function opencode_terminal_live()
  local buf = opencode_terminal_buf()
  if not buf then
    return false
  end
  -- only take precedence over plain sibling scrolling while the terminal
  -- window is actually visible in the current tabpage
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.api.nvim_win_get_buf(win) == buf then
      return true
    end
  end
  return false
end

-- opencode.nvim v2 has no TUI command API; drive the TUI with its default keys:
-- pageup/pagedown scroll messages, shift+tab cycles agents
local function send_opencode(keys)
  local buf = opencode_terminal_buf()
  local job = buf and vim.b[buf].terminal_job_id
  if not job then
    return false
  end
  return pcall(vim.api.nvim_chan_send, job, keys)
end

local function scroll_opencode(up)
  return send_opencode(up and "\27[5~" or "\27[6~")
end

local function scroll_other_window(up)
  if opencode_terminal_live() and scroll_opencode(up) then
    return
  end
  target_scroll(up)
end

local function mention_line()
  local path = vim.api.nvim_buf_get_name(0)
  if path == "" then
    return
  end
  local line = vim.api.nvim_win_get_cursor(0)[1]
  require("opencode").mention(path, line, line)
end

local function mention_buffer()
  local path = vim.api.nvim_buf_get_name(0)
  if path ~= "" then
    require("opencode").mention(path)
  end
end

return {
  "nickjvandyke/opencode.nvim",
  branch = "main",
  config = function()
    ---@type opencode.Opts
    vim.g.opencode_opts = {
      reload = { enabled = true },
      quickfix = { enabled = true, open = "first" },
    }

    vim.keymap.set("n", "<leader>a<space>", function()
      Snacks.terminal.toggle(opencode_cmd, snacks_terminal_opts)
    end, { desc = "Toggle" })

    vim.keymap.set("n", "<leader>a<tab>", function()
      if not send_opencode("\27[Z") then
        vim.notify("No opencode terminal", vim.log.levels.WARN)
      end
    end, { desc = "Switch Agent/Mode" })

    vim.keymap.set("n", "<leader>ab", mention_buffer, { desc = "Mention Buffer" })

    vim.keymap.set("n", "<leader>at", mention_line, { desc = "Mention Line" })

    vim.keymap.set("x", "<leader>as", function()
      return require("opencode").operator()
    end, { desc = "Mention(visual)", expr = true })

    vim.keymap.set("n", "<leader>as", function()
      return require("opencode").operator() .. "_"
    end, { desc = "Mention(normal)", expr = true })

    -- opencode terminal shortcuts
    vim.keymap.set("t", "<a-k>", function()
      if vim.bo.filetype ~= "snacks_terminal" then
        return
      end
      send_opencode("\27[5~")
    end, { desc = "Scroll Up" })

    vim.keymap.set("t", "<a-j>", function()
      if vim.bo.filetype ~= "snacks_terminal" then
        return
      end
      send_opencode("\27[6~")
    end, { desc = "Scroll Down" })

    vim.keymap.set("n", "<c-s-k>", function()
      scroll_other_window(true)
    end, { desc = "Scroll Another Window Up" })

    vim.keymap.set("n", "<c-s-j>", function()
      scroll_other_window(false)
    end, { desc = "Scroll Another Window down" })
  end,
}
