-- Minimal test harness.
-- Tests call t.assert_eq, t.assert_ok, etc.
-- On failure, error() is raised with context, which the Rust test runner catches.

t = {}

local function fmt(v)
    if type(v) == "table" then
        local parts = {}
        for k, val in pairs(v) do
            parts[#parts + 1] = tostring(k) .. "=" .. fmt(val)
        end
        return "{" .. table.concat(parts, ", ") .. "}"
    end
    return tostring(v)
end

function t.assert_eq(got, expected, msg)
    if got ~= expected then
        error((msg or "assert_eq") .. ": expected " .. fmt(expected) .. ", got " .. fmt(got), 2)
    end
end

function t.assert_ok(result, msg)
    if not result or not result.ok then
        local detail = result and result.error or "nil result"
        error((msg or "assert_ok") .. ": " .. tostring(detail), 2)
    end
    return result
end

function t.assert_err(result, msg)
    if result and result.ok then
        error((msg or "assert_err") .. ": expected error, got ok", 2)
    end
    return result
end

function t.assert_field(tbl, key, expected, msg)
    local got = tbl[key]
    if got ~= expected then
        error((msg or "assert_field") .. ": " .. key .. " expected " .. fmt(expected) .. ", got " .. fmt(got), 2)
    end
end
