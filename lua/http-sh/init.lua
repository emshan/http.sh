local M = {}

M.http_sh_path = vim.fn.expand("~/.local/bin/http.sh")
M.display = "side_window"

local ns = vim.api.nvim_create_namespace("http-sh")

local function get_preamble()
    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
    local preamble = {}
    for _, line in ipairs(lines) do
        if line:match("^%-%-%-$") then return preamble end
        table.insert(preamble, line)
    end
    return {}
end

local function get_section_at_cursor()
    local cursor = vim.api.nvim_win_get_cursor(0)[1]
    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)

    local seps = {}
    for i, line in ipairs(lines) do
        if line:match("^%-%-%-$") then table.insert(seps, i) end
    end

    if #seps == 0 then return lines, #lines end
    if cursor <= seps[1] then return nil, nil end

    local start_row = seps[1] + 1
    local end_row = #lines
    for i = 2, #seps do
        if cursor <= seps[i] then
            end_row = seps[i] - 1
            break
        end
        start_row = seps[i] + 1
    end

    local section = {}
    for i = start_row, end_row do
        table.insert(section, lines[i])
    end
    return section, end_row
end

local function find_block_at_cursor()
    local cursor = vim.api.nvim_win_get_cursor(0)[1]
    local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)

    local start_row, end_row
    for i = cursor, 1, -1 do
        if lines[i]:match("^@curl") then start_row = i; break end
        if lines[i]:match("^@end") then return nil, nil end
    end
    if not start_row then return nil, nil end

    for i = cursor, #lines do
        if lines[i]:match("^@end") then end_row = i; break end
    end
    if not end_row then return nil, nil end

    local block = {}
    for i = start_row, end_row do
        table.insert(block, lines[i])
    end
    return block, end_row
end

local function hl_for_line(line)
    if line:match("^>>>") then return "DiagnosticInfo" end
    if line:match("^<<<") then return "DiagnosticWarn" end
    if line:match("^HTTP/%S+ 2%d%d") then return "DiagnosticOk" end
    if line:match("^HTTP/%S+ [45]%d%d") then return "DiagnosticError" end
    return "Comment"
end

local function render_virtual_lines(bufnr, end_row, result)
    vim.api.nvim_buf_clear_namespace(bufnr, ns, end_row - 1, end_row)

    local virt_lines = {}
    for _, line in ipairs(vim.split(result, "\n")) do
        table.insert(virt_lines, { { " " .. line, hl_for_line(line) } })
    end

    vim.api.nvim_buf_set_extmark(bufnr, ns, end_row - 1, 0, {
        virt_lines = virt_lines,
        virt_lines_above = false,
    })
end

local function render_popup(result)
    local buf = vim.api.nvim_create_buf(false, true)
    local lines = vim.split(result, "\n")
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.api.nvim_set_option_value("modifiable", false, { buf = buf })

    local width = math.floor(vim.o.columns * 0.8)
    local height = math.min(math.floor(vim.o.lines * 0.7), #lines + 2)
    vim.api.nvim_open_win(buf, true, {
        relative = "editor",
        width = width,
        height = height,
        col = math.floor((vim.o.columns - width) / 2),
        row = math.floor((vim.o.lines - height) / 2),
        style = "minimal",
        border = "rounded",
        title = " HTTP Response ",
        title_pos = "center",
    })

    vim.keymap.set("n", "q", ":close<CR>", { buffer = buf, silent = true })
    vim.keymap.set("n", "<Esc>", ":close<CR>", { buffer = buf, silent = true })
end

local function render_side_window(result)
    local existing
    for _, win in ipairs(vim.api.nvim_list_wins()) do
        local buf = vim.api.nvim_win_get_buf(win)
        if vim.b[buf].http_sh_response then
            existing = { win = win, buf = buf }
            break
        end
    end

    local buf, win
    if existing then
        buf, win = existing.buf, existing.win
        vim.api.nvim_set_option_value("modifiable", true, { buf = buf })
    else
        buf = vim.api.nvim_create_buf(false, true)
        vim.b[buf].http_sh_response = true
        vim.cmd("vsplit")
        win = vim.api.nvim_get_current_win()
        vim.api.nvim_win_set_buf(win, buf)
        vim.cmd("wincmd p")
    end

    vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(result, "\n"))
    vim.api.nvim_set_option_value("modifiable", false, { buf = buf })
    vim.keymap.set("n", "q", ":close<CR>", { buffer = buf, silent = true })
end

local function show_result(bufnr, end_row, result)
    if M.display == "virtual_lines" then
        render_virtual_lines(bufnr, end_row, result)
    elseif M.display == "popup" then
        render_popup(result)
    elseif M.display == "side_window" then
        render_side_window(result)
    end
end

local function execute(script, bufnr, end_row)
    local tmp = vim.fn.tempname()
    local f = io.open(tmp, "w")
    f:write(script)
    f:close()

    if M.display == "virtual_lines" then
        vim.api.nvim_buf_clear_namespace(bufnr, ns, end_row - 1, end_row)
        vim.api.nvim_buf_set_extmark(bufnr, ns, end_row - 1, 0, {
            virt_lines = { { { "  requesting...", "DiagnosticWarn" } } },
            virt_lines_above = false,
        })
    end

    vim.fn.jobstart(M.http_sh_path .. " " .. vim.fn.shellescape(tmp), {
        stdout_buffered = true,
        on_stdout = function(_, data)
            vim.fn.delete(tmp)
            local result = table.concat(data, "\n"):gsub("\r", "")
            vim.schedule(function()
                show_result(bufnr, end_row, result)
            end)
        end,
    })
end

local function build_script(lines)
    local preamble = get_preamble()
    local parts = {}
    if #preamble > 0 then
        table.insert(parts, table.concat(preamble, "\n"))
    end
    table.insert(parts, table.concat(lines, "\n"))
    return table.concat(parts, "\n")
end

local dump_epilogue = '\n_http_dump 2>/dev/null || { echo ">>>"; echo "$DUMP_REQ"; [ -n "$HTTP_REQ_BODY" ] && echo "" && echo "$HTTP_REQ_BODY"; echo ""; echo "<<<"; echo "$DUMP_RES"; echo ""; if command -v jq &>/dev/null && echo "$HTTP_BODY" | jq . &>/dev/null; then echo "$HTTP_BODY" | jq .; else echo "$HTTP_BODY"; fi; }'

function M.exec_current()
    local bufnr = vim.api.nvim_get_current_buf()

    local block, block_end = find_block_at_cursor()
    if block then
        execute(build_script(block) .. dump_epilogue, bufnr, block_end)
        return
    end

    local section, section_end = get_section_at_cursor()
    if not section or #section == 0 then
        vim.notify("No section found", vim.log.levels.WARN)
        return
    end
    execute(build_script(section), bufnr, section_end)
end

function M.exec_visual_selection()
    local s = vim.fn.getpos("'<")[2]
    local e = vim.fn.getpos("'>")[2]
    local selected = vim.api.nvim_buf_get_lines(0, s - 1, e, false)
    execute(build_script(selected), vim.api.nvim_get_current_buf(), e)
end

function M.clear()
    vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)
end

function M.setup(opts)
    opts = opts or {}
    if opts.http_sh_path then M.http_sh_path = opts.http_sh_path end
    if opts.display then M.display = opts.display end

    vim.filetype.add({ extension = { http = "httpsh" } })

    vim.api.nvim_create_user_command("HttpExec", M.exec_current, {})
    vim.api.nvim_create_user_command("HttpExecVisual", M.exec_visual_selection, { range = true })
    vim.api.nvim_create_user_command("HttpClear", M.clear, {})
end

return M
