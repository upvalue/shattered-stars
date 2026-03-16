use shattered_stars::scripting::LuaEngine;

fn engine() -> LuaEngine {
    let engine = LuaEngine::new("./lua", None).expect("failed to init lua engine");
    engine.load_file("./lua/test/lib.lua").expect("failed to load test lib");
    engine
}

#[test]
fn test_ttt() {
    let engine = engine();
    engine
        .load_file("./lua/test/test_ttt.lua")
        .expect("ttt tests failed");
}
