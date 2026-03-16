-- Tic-Tac-Toe
-- Usage:
--   ttt.new()              → create a new game, returns game state
--   ttt.move("1", 5)       → place mark at position 5
--   ttt.board("1")         → get current board
--   ttt.status("1")        → get game status

ttt = {}

local games = {}
local next_id = 1

local function empty_board()
    local b = {}
    for i = 1, 9 do b[i] = 0 end
    return b
end

local WIN_LINES = {
    {1,2,3}, {4,5,6}, {7,8,9}, -- rows
    {1,4,7}, {2,5,8}, {3,6,9}, -- cols
    {1,5,9}, {3,5,7},          -- diags
}

local function check_winner(board)
    for _, line in ipairs(WIN_LINES) do
        local a, b, c = board[line[1]], board[line[2]], board[line[3]]
        if a ~= 0 and a == b and b == c then
            return a
        end
    end
    for i = 1, 9 do
        if board[i] == 0 then return nil end
    end
    return 0 -- draw
end

local function game_data(game)
    local winner = check_winner(game.board)
    local status = "in_progress"
    if winner == 1 then status = "x_wins"
    elseif winner == 2 then status = "o_wins"
    elseif winner == 0 then status = "draw"
    end
    return {
        ok = true,
        data = {
            game_id = game.id,
            board = game.board,
            turn = game.turn,
            status = status,
        }
    }
end

function ttt.new()
    local id = tostring(next_id)
    next_id = next_id + 1
    games[id] = {
        id = id,
        board = empty_board(),
        turn = 1, -- 1=X, 2=O
    }
    log.info("new ttt game: " .. id)
    return game_data(games[id])
end

function ttt.move(game_id, position)
    local id = tostring(game_id)
    local game = games[id]
    if not game then
        return { ok = false, error = "game not found: " .. id }
    end

    if check_winner(game.board) ~= nil then
        return { ok = false, error = "game is already over" }
    end

    local pos = tonumber(position)
    if not pos or pos < 1 or pos > 9 or pos ~= math.floor(pos) then
        return { ok = false, error = "position must be integer 1-9" }
    end

    if game.board[pos] ~= 0 then
        return { ok = false, error = "position " .. pos .. " is already occupied" }
    end

    game.board[pos] = game.turn
    game.turn = (game.turn == 1) and 2 or 1

    return game_data(game)
end

function ttt.board(game_id)
    local id = tostring(game_id)
    local game = games[id]
    if not game then
        return { ok = false, error = "game not found: " .. id }
    end
    return game_data(game)
end

function ttt.status(game_id)
    return ttt.board(game_id)
end
