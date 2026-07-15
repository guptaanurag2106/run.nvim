local config = require("run.config")
local M = {}

---Creates a floating input window at the bottom
---@param opts table { prompt: string, default: string, history: table }
---@param on_confirm function Callback(input: string|nil)
---@return nil
M.input = function(opts, on_confirm)
    local buf = vim.api.nvim_create_buf(false, true)

    -- Position at the very bottom
    local rows = vim.o.lines - 2 -- -1 for command line, and 1 for new window
    if vim.o.cmdheight == 0 then
        rows = vim.o.lines - 1
    end

    local win_opts = {
        relative = "editor",
        row = rows,
        col = 0,
        width = vim.o.columns,
        height = 1,
        style = "minimal",
        border = config.options.ui.border,
    }

    local win = vim.api.nvim_open_win(buf, true, win_opts)

    local lines = {}
    if opts.history then
        for _, item in ipairs(opts.history) do
            table.insert(lines, item)
        end
    end

    local history_count = #lines

    if #opts.default > 0 then
        table.insert(lines, opts.default)
    end

    local original_lines = vim.deepcopy(lines)

    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)

    local ns_id = vim.api.nvim_create_namespace("run_input")
    local prompt_text = opts.prompt
    local function apply_prompt()
        vim.api.nvim_buf_clear_namespace(buf, ns_id, 0, -1)

        local curr_row = vim.api.nvim_win_get_cursor(win)[1]
        vim.api.nvim_buf_set_extmark(buf, ns_id, curr_row - 1, 0, {
            virt_text = { { prompt_text, config.options.ui.prompt_hl } },
            virt_text_pos = "inline",
            right_gravity = false,
        })
    end

    if prompt_text then
        apply_prompt()

        -- Re-apply prompt on text change, kinda slow but will see later
        local group = vim.api.nvim_create_augroup("RunInputPrompt", { clear = true })
        vim.api.nvim_create_autocmd({ "CursorMoved", "TextChangedI" }, {
            buffer = buf,
            callback = apply_prompt,
            group = group,
        })
    end

    if #lines > 0 then
        vim.api.nvim_win_set_cursor(win, { #lines, #lines[#lines] })
    end

    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].filetype = "run_input"

    local function close()
        if vim.api.nvim_win_is_valid(win) then
            vim.api.nvim_win_close(win, true)
        end
    end

    local map = function(mode, lhs, rhs)
        vim.keymap.set(mode, lhs, rhs, { buffer = buf, nowait = true, silent = true })
    end

    map({ "i", "n" }, "<CR>", function()
        local row = vim.api.nvim_win_get_cursor(win)[1]
        local line = vim.api.nvim_get_current_line()
        vim.cmd.stopinsert()
        close()
        on_confirm(line, {
            history_index = row <= history_count and row or nil,
            changed = line ~= original_lines[row],
        })
    end)

    map("i", "<C-c>", function()
        vim.cmd.stopinsert()
        close()
        on_confirm(nil)
    end)

    map("n", "<Esc>", function()
        close()
        on_confirm(nil)
    end)

    -- Set CWD locally for this window so native file completion works
    if opts.cwd and opts.cwd ~= "" then
        vim.api.nvim_win_call(win, function()
            if vim.fn.getcwd() ~= opts.cwd then
                vim.cmd.lcd(opts.cwd)
            end
        end)
    end
end

return M
