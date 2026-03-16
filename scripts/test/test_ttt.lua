-- Tic-Tac-Toe tests

-- New game
local r = t.assert_ok(ttt.new(), "new game")
local g = r.data
t.assert_eq(g.status, "in_progress", "new game status")
t.assert_eq(g.turn, 1, "new game starts with X")
t.assert_eq(#g.board, 9, "board has 9 cells")

local id = g.game_id

-- X plays center
r = t.assert_ok(ttt.move(id, 5), "X move center")
t.assert_field(r.data, "turn", 2, "after X move")
t.assert_eq(r.data.board[5], 1, "center is X")

-- O plays corner
r = t.assert_ok(ttt.move(id, 1), "O move corner")
t.assert_field(r.data, "turn", 1, "after O move")
t.assert_eq(r.data.board[1], 2, "corner is O")

-- Can't play occupied square
r = t.assert_err(ttt.move(id, 5), "occupied square")

-- Invalid position
r = t.assert_err(ttt.move(id, 0), "pos 0 invalid")
r = t.assert_err(ttt.move(id, 10), "pos 10 invalid")

-- Board query works
r = t.assert_ok(ttt.board(id), "board query")
t.assert_eq(r.data.board[5], 1, "board shows X at center")
t.assert_eq(r.data.board[1], 2, "board shows O at corner")

-- Nonexistent game
r = t.assert_err(ttt.board("999"), "nonexistent game")

-- Play to X win: X has 5, now X plays 9, O plays 2, X plays 3 (not a win yet)
-- Let's start fresh for a clean win test
r = t.assert_ok(ttt.new(), "win test game")
local w = r.data.game_id

-- X: 1
t.assert_ok(ttt.move(w, 1), "win: X plays 1")
-- O: 4
t.assert_ok(ttt.move(w, 4), "win: O plays 4")
-- X: 2
t.assert_ok(ttt.move(w, 2), "win: X plays 2")
-- O: 5
t.assert_ok(ttt.move(w, 5), "win: O plays 5")
-- X: 3 → top row, X wins
r = t.assert_ok(ttt.move(w, 3), "win: X plays 3")
t.assert_field(r.data, "status", "x_wins", "X should win")

-- Can't move after game over
r = t.assert_err(ttt.move(w, 7), "move after game over")

-- Draw game
r = t.assert_ok(ttt.new(), "draw test game")
local d = r.data.game_id

-- X O X
-- X X O
-- O X O
t.assert_ok(ttt.move(d, 1), "draw: X=1") -- X
t.assert_ok(ttt.move(d, 2), "draw: O=2") -- O
t.assert_ok(ttt.move(d, 3), "draw: X=3") -- X
t.assert_ok(ttt.move(d, 6), "draw: O=6") -- O
t.assert_ok(ttt.move(d, 4), "draw: X=4") -- X
t.assert_ok(ttt.move(d, 7), "draw: O=7") -- O
t.assert_ok(ttt.move(d, 5), "draw: X=5") -- X
t.assert_ok(ttt.move(d, 9), "draw: O=9") -- O
r = t.assert_ok(ttt.move(d, 8), "draw: X=8") -- X
t.assert_field(r.data, "status", "draw", "should be draw")

log.info("all ttt tests passed")
