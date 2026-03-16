-- Built-in helpers
-- shutdown() is provided by the Rust runtime

function echo(msg)
    return { ok = true, data = msg }
end
