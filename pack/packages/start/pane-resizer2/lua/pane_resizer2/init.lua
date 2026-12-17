-- init.lua
-- Entry point for the Pane Resizer plugin, setting up user configuration and auto commands

local api = vim.api
local config = require("pane_resizer2.config")
local resize = require("pane_resizer2.resize")
local utils = require("pane_resizer2.utils")

local M = {}

-- Setup function to initialize the plugin with customizable options
function M.setup(opts)
	opts = opts or {}
	config.NVIMTREE_WIDTH = opts.NVIMTREE_WIDTH or config.NVIMTREE_WIDTH
	config.FOCUSED_WIDTH_PERCENTAGE = opts.FOCUSED_WIDTH_PERCENTAGE or config.FOCUSED_WIDTH_PERCENTAGE
	config.ENABLED = opts.ENABLED

	api.nvim_create_autocmd("WinEnter", {
		group = api.nvim_create_augroup("AutoResizePanes", { clear = true }),
		callback = function()
			if not config.ENABLED then
				return
			end
			local current_buf = api.nvim_buf_get_name(api.nvim_get_current_buf())
			if not current_buf:match("NvimTree_") and not current_buf:match("neo") then
				resize.resize_focused_pane()
			end
		end,
	})

	api.nvim_create_autocmd("BufWinEnter", {
		group = api.nvim_create_augroup("DisableWrapOnOpen", { clear = true }),
		callback = function()
			if not config.ENABLED then
				return
			end
			utils.disable_wrap(0)
		end,
	})

	api.nvim_create_autocmd("BufWinEnter", {
		pattern = "neo*",
		callback = function()
			if not config.ENABLED then
				return
			end
			local nvimtree_win = api.nvim_get_current_win()
			api.nvim_win_set_width(nvimtree_win, config.NVIMTREE_WIDTH)
		end,
	})

	api.nvim_create_autocmd("BufWinEnter", {
		pattern = "NvimTree_*",
		callback = function()
			if not config.ENABLED then
				return
			end
			local nvimtree_win = api.nvim_get_current_win()
			api.nvim_win_set_width(nvimtree_win, config.NVIMTREE_WIDTH)
		end,
	})

	api.nvim_create_autocmd("WinLeave", {
		pattern = "*",
		callback = function()
			if not config.ENABLED then
				return
			end
			local current_buf = api.nvim_buf_get_name(api.nvim_get_current_buf())
			if current_buf:match("NvimTree_") and not current_buf:match("neo") then
				local nvimtree_win = api.nvim_get_current_win()
				api.nvim_win_set_width(nvimtree_win, config.NVIMTREE_WIDTH)
			end
		end,
	})
end

function M.toggle_enabled()
	config.ENABLED = not config.ENABLED
end

vim.api.nvim_set_keymap('n', '<C-w>z', ":lua require('pane_resizer2').toggle_enabled()<CR>", {noremap = true, silent = true, nowait = true, desc = "Toggle Pane Resizing"})

return M
