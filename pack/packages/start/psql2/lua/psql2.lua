local PSQL = {
  config = {
    -- postgresql database name
    -- dev environment is assumed for this plugin
    -- thus no user name, password is provided here to make it simple
    database_conn       = 'postgres://postgres:password@localhost:5432/postgres',

    -- shortcut to execute query under the cursor line
    execute_line        = '<leader>qe',
    -- shortcut to execute query in selected text
    execute_selection   = '<leader>qe',
    -- shortcut to execute query in current paragraph
    execute_paragraph   = '<leader>qr',
    -- shortcut to execute markdown block
    execute_block       = '<leader>qb',

    -- shortcut to close latest result bufer
    close_latest_result = '<leader>qw',
    -- shortcut to close all result buffers
    close_all_results   = '<leader>qW',

    change_connection   = '<leader>qc',
  },
  last_window = false,
  split_cmd = 'vsplit',
  alt_split_cmd = 'split'
}

function PSQL.toggle_split()
  local tmp = PSQL.split_cmd
  PSQL.split_cmd = PSQL.alt_split_cmd
  PSQL.alt_split_cmd = tmp
end

local query_result_buffers = {}

local function run_query(query)
  -- strip leading and trailing spaces
  local orig = query
  query = string.gsub(query, '^%s*(.-)%s*$', '%1')

  if (query == nil or query == '') then
    print('psql plugin: query is empty')
    return
  end

  -- open horizontally split new window
  local win = vim.api.nvim_get_current_win()
  local buf = vim.api.nvim_create_buf(true, true)
  if PSQL.last_window ~= false and vim.api.nvim_win_is_valid(PSQL.last_window) then
    vim.api.nvim_win_call(PSQL.last_window, function()
      vim.cmd(PSQL.split_cmd)
      win = vim.api.nvim_get_current_win()
      vim.api.nvim_win_set_buf(win, buf)
      PSQL.last_window = vim.api.nvim_get_current_win()
    end)
  else
    if (PSQL.split_cmd ~= 'vsplit') then
      PSQL.toggle_split()
    end
    vim.api.nvim_win_call(0, function()
      vim.cmd(PSQL.split_cmd)
      win = vim.api.nvim_get_current_win()
      vim.api.nvim_win_set_buf(win, buf)
      PSQL.last_window = vim.api.nvim_get_current_win()
    end)
  end

  -- remember new buffer for later to be able to close it
  table.insert(query_result_buffers, buf)

  -- format query into a single line for buffer display
  local query_lines = vim.split(query, '\n')
  local display_parts = {}
  for _, line in ipairs(query_lines) do
    local trimmed = string.gsub(line, '^%s*(.-)%s*$', '%1')
    if trimmed ~= '' then
      trimmed = string.gsub(trimmed, '%-%-%s*(.-)$', '')
      if trimmed ~= '' then
        table.insert(display_parts, trimmed)
      end
    end
  end
  table.insert(display_parts, '')
  local display_query = table.concat(display_parts, ' ')

  -- show "Running ..." text until query is finished executing
  vim.api.nvim_buf_set_lines(buf, 0, -1, true, {'# Running...', display_query, ''})
  vim.cmd('redraw')

  -- save query to a temp file
  local tmp_file = os.tmpname()
  local f = io.open(tmp_file, 'w+')
  f:write('\\set QUIET 1 \n')            -- no console output for the following commands
  f:write('\\timing on \n')              -- show timing of queries
  f:write('\\pset null <NULL> \n')       -- show nulls as "<NULL>"
  f:write('\\pset linestyle unicode \n') -- use prettier lines inside the table
  f:write('\\pset border 2 \n')          -- show pretty lines outside the table
  f:write(query)
  f:write('\n')
  f:close()

  -- execute query
  local result = vim.fn.systemlist('psql ' .. PSQL.config.database_conn .. ' -f ' .. tmp_file)

  os.remove(tmp_file)

  -- replace result buffer with query results
  vim.api.nvim_buf_set_lines(buf, 0, -1, true, display_parts)
  table.remove(result, 1)
  table.remove(result, 1)
  table.remove(result, 1)
  table.remove(result, 1)
  vim.api.nvim_buf_set_lines(buf, -1, -1, true, result)

  PSQL.toggle_split()

end

function PSQL.get_connection()
  vim.ui.input({
    prompt = 'Enter Connection URL: ',
    default = PSQL.config.database_conn,
  }, function(input)
    -- 'input' is nil if the user canceled the prompt
    if not input or input == '' then
      return
    end

      PSQL.config.database_conn = input
  end)

end

function PSQL.query_current_line()
  local line_number = vim.api.nvim_win_get_cursor(0)[1]
  local query = vim.api.nvim_buf_get_lines(0, line_number - 1, line_number, false)

  query = query[1]
  return run_query(query)
end

function PSQL.query_selection()
  local selection_start = vim.api.nvim_buf_get_mark(0, "<")
  local selection_end = vim.api.nvim_buf_get_mark(0, ">")

  local line1 = selection_start[1]
  local col1 = selection_start[2]
  local line2 = selection_end[1]
  local col2 = selection_end[2] + 1

  if line1 == 0 or line2 == 0 then
    print('psql plugin: no selection found')
    return
  end

  if line1 > line2 or (line1 == line2 and col1 > col2) then
    line1, line2 = line2, line1
    col1, col2 = col2, col1
  end

  local total_lines = vim.api.nvim_buf_line_count(0)
  line1 = math.max(1, math.min(line1, total_lines))
  line2 = math.max(1, math.min(line2, total_lines))

  local lines = vim.api.nvim_buf_get_lines(0, line1 - 1, line2, false)
  if #lines == 0 then
    print('psql plugin: selection is empty')
    return
  end

  local query = ''

  if line2 == line1 then
    query = string.sub(lines[1], col1+1, col2)
  else
    query = string.sub(lines[1], col1+1)

    for i = 2, #lines - 1 do
      query = query .. '\n' .. lines[i]
    end

    local last_line = lines[#lines]
    query = query .. '\n' .. string.sub(last_line, 1, col2)
  end

  -- debug info. In case I need it again, to not have to look it up
  -- query = string.format("/* block selection %s:%s, %s:%s */", line1, col1, line2, col2) .. query
  return run_query(query)
end

function PSQL.query_block()
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local all_lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local total_lines = #all_lines

  local matchStart = '^```(`*)(%a*)%s*$'
  local matchEnd = '^``(`*)%s*$'

  if total_lines == 0 then
    print('psql plugin: buffer is empty')
    return
  end
  
  if all_lines[cursor_line]:match('^%s*$') then
    print('psql plugin: cursor is on an empty line')
    return
  end

  local cursor_in_block = false
  local iter_in_block = false
  local stack = {}
  local iter_line = 1
  local cursor_pos = 'mid'

  while iter_line < total_lines do
    local pos = 'mid'
    local startExtra, startLang = all_lines[iter_line]:match(matchStart)
    local isStart = startExtra ~= nil
    if isStart then
      if startLang ~= "" then
        table.insert(stack, startExtra)
        pos = 'start'
      elseif #stack > 0 and stack[#stack] == startExtra then
        table.remove(stack)
        pos = 'end'
      else
        table.insert(stack, startExtra)
        pos = 'start'
      end
    end
    
    if iter_line == cursor_line then
      cursor_pos = pos
      if isStart then
        cursor_in_block = true
      else
        cursor_in_block = (#stack ~= 0)
      end
    end
    iter_line = iter_line + 1
  end

  if not cursor_in_block then
    if #stack ~= 0 then
      print('psql plugin: could not figure out code block to run (cursor is malformed)')
      return
    end

    print('psql plugin: cursor not in a code block!')
    return
  end
  if #stack ~= 0 then
    print('psql plugin: document is malformed, will try our best')
  end

  local line1 = cursor_line
  if cursor_pos == 'start' then
    line1 = line1 + 1
  else
    while line1 > 1 and not all_lines[line1 - 1]:match(matchStart) do
      line1 = line1 - 1
    end
  end

  local line2 = cursor_line
  if cursor_pos == 'end' then
    line2 = line2 - 1
  else
    while line2 < total_lines and not all_lines[line2 + 1]:match(matchEnd) do
      line2 = line2 + 1
    end
  end

  local lines = {}
  for i = line1, line2 do
    table.insert(lines, all_lines[i])
  end
  local query = table.concat(lines, '\n')

  if query:match('^%s*$') then
    print('psql plugin: empty block detected!')
    return
  end

  return run_query(query)
end

function PSQL.query_paragraph()
  local cursor_line = vim.api.nvim_win_get_cursor(0)[1]
  local all_lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local total_lines = #all_lines

  local matchl = '^%s*$'
  local matchStart = '^```sql%s*$'
  local matchEnd = '^```%s*$'

  if total_lines == 0 then
    print('psql plugin: buffer is empty')
    return
  end

  
  if all_lines[cursor_line]:match('^%s*$') then
    print('psql plugin: cursor is on an empty line')
    return
  end

  local line1 = cursor_line
  while line1 > 1 and not (all_lines[line1 - 1]:match(matchl) or all_lines[line1 - 1]:match(matchStart)) do
    line1 = line1 - 1
  end

  local line2 = cursor_line
  while line2 < total_lines and not (all_lines[line2 + 1]:match(matchl) or all_lines[line2 + 1]:match(matchEnd)) do
    line2 = line2 + 1
  end

  local lines = {}
  for i = line1, line2 do
    table.insert(lines, all_lines[i])
  end
  local query = table.concat(lines, '\n')

  return run_query(query)
end

function PSQL.close_latest_result()
  local buf = table.remove(query_result_buffers)
  if buf == nil then return end

  vim.cmd('bd ' .. buf)
end

function PSQL.close_all_results()
  while #query_result_buffers > 0 do
    local buf = table.remove(query_result_buffers)

    vim.cmd('bd ' .. buf)
  end
end

function PSQL.setup(config)
  PSQL.config = vim.tbl_extend('force', PSQL.config, config or {})

  if PSQL.config.database_conn == '' then
    error('psql plugin: database_conn was not provided')
  end

  vim.api.nvim_set_keymap('n', PSQL.config.execute_paragraph, ":lua require('psql2').query_paragraph()<CR>", {noremap = true, silent = true, nowait = true, desc = "Execute Paragraph"})
  vim.api.nvim_set_keymap('n', PSQL.config.execute_line, ":lua require('psql2').query_current_line()<CR>", {noremap = true, silent = true, nowait = true, desc = "Execute Current Line"})
  vim.api.nvim_set_keymap('v', PSQL.config.execute_selection, ":lua require('psql2').query_selection()<CR>", {noremap = true, silent = true, nowait = true, desc = "Execute Query Selection"})
  vim.api.nvim_set_keymap('n', PSQL.config.change_connection, ":lua require('psql2').get_connection()<CR>", {noremap = true, silent = true, nowait = true, desc = "Set Database Connection String"})
  vim.api.nvim_set_keymap('v', PSQL.config.change_connection, ":lua require('psql2').get_connection()<CR>", {noremap = true, silent = true, nowait = true, desc = "Set Database Connection String"})
  vim.api.nvim_set_keymap('n', PSQL.config.execute_block, ":lua require('psql2').query_block()<CR>", {noremap = true, silent = true, nowait = true, desc = "Execute Markdown Block"})

  vim.api.nvim_set_keymap('n', PSQL.config.close_latest_result, ":lua require('psql2').close_latest_result()<CR>", {noremap = true, silent = true, nowait = true, desc = "Close Latest Result"})
  vim.api.nvim_set_keymap('n', PSQL.config.close_all_results, ":lua require('psql2').close_all_results()<CR>", {noremap = true, silent = true, nowait = true, desc = "close All Results"})

end

return PSQL
