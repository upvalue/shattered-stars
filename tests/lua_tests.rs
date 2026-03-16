use shattered_stars::scripting::LuaEngine;

fn engine() -> LuaEngine {
    let engine = LuaEngine::new("./scripts", None).expect("failed to init lua engine");
    engine.load_file("./scripts/test/lib.lua").expect("failed to load test lib");
    engine
}

#[test]
fn test_ttt() {
    let engine = engine();
    engine
        .load_file("./scripts/test/test_ttt.lua")
        .expect("ttt tests failed");
}
