//! Which lambda parameters can still pin an unresolved receiver (design.md
//! "Generalized rank is not evidence that an edge can pin a constrained var").
//! A body-required `where` contract a use copies can run with no value of its
//! receiver's type, so only a parameter of a lambda whose body holds the use
//! pins it. A use outside the lambda, like `Json.parse` before `map_ok`, runs
//! whether or not the lambda is ever called: when nothing else determines its
//! receiver, the use is reported as a missing method, exactly as the same
//! function written with `match` is, and never reaches lowering as a dispatch
//! on a value that can never exist. A dispatch on a value of the receiver's
//! type needs that value, so any lambda parameter that reaches the receiver
//! still pins it, wherever the dispatch is.

const TestEnv = @import("TestEnv.zig");

test "a method call on a map_ok callback's parameter does not pin the parser the use outside it copied" {
    var test_env = try TestEnv.init("Test",
        \\parse_dropped : Str -> Try(List(U64), [InvalidJson(Str)])
        \\parse_dropped = |text| Json.parse(text).map_ok(|l| l.drop_last(1))
    );
    defer test_env.deinit();

    try test_env.assertOneTypeProblemMsgContains("Missing Method", "This `parser_for` call is on a value of type `a`, which never resolved to a concrete type");
}

test "the match form of the same function is rejected the same way" {
    var test_env = try TestEnv.init("Test",
        \\parse_dropped : Str -> Try(List(U64), [InvalidJson(Str)])
        \\parse_dropped = |text| match Json.parse(text) {
        \\    Ok(l) => Ok(l.drop_last(1))
        \\    Err(e) => Err(e)
        \\}
    );
    defer test_env.deinit();

    try test_env.assertOneTypeProblemMsgContains("Missing Method", "This `parser_for` call is on a value of type `a`, which never resolved to a concrete type");
}

test "a map_ok callback whose result type says nothing about its parameter leaves the parser unpinned" {
    var test_env = try TestEnv.init("Test",
        \\parse_len : Str -> Try(U64, [InvalidJson(Str)])
        \\parse_len = |text| Json.parse(text).map_ok(|l| l.len())
    );
    defer test_env.deinit();

    try test_env.assertOneTypeProblemMsgContains("Missing Method", "never resolved to a concrete type");
}

test "a map_both callback's parameter does not pin the parser the use outside it copied" {
    var test_env = try TestEnv.init("Test",
        \\parse_both : Str -> Try(List(U64), [InvalidJson(Str)])
        \\parse_both = |text| Json.parse(text).map_both(|l| l.drop_last(1), |e| e)
    );
    defer test_env.deinit();

    try test_env.assertOneTypeProblemMsgContains("Missing Method", "never resolved to a concrete type");
}

test "a callback's parameter does not pin a parser another callback's body holds" {
    var test_env = try TestEnv.init("Test",
        \\lengths : List(Str) -> List(U64)
        \\lengths = |texts| texts.map(|t| Json.parse(t)).map(|r| match r {
        \\    Ok(l) => l.len()
        \\    Err(_) => 0
        \\})
    );
    defer test_env.deinit();

    try test_env.assertOneTypeProblemMsgContains("Missing Method", "never resolved to a concrete type");
}

test "a callback that calls the payload's type's function by name determines the payload" {
    var test_env = try TestEnv.init("Test",
        \\parse_explicit : Str -> Try(List(U64), [InvalidJson(Str)])
        \\parse_explicit = |text| Json.parse(text).map_ok(|l| List.drop_last(l, 1))
    );
    defer test_env.deinit();

    try test_env.assertNoErrors();
}

test "a never-called lambda's parameter pins a dispatch its body holds" {
    var test_env = try TestEnv.init("Test",
        \\ignore = |_f| 0
        \\
        \\out = ignore(|x| x.to_str())
    );
    defer test_env.deinit();

    try test_env.assertNoErrors();
}

test "a never-called lambda's parameter pins a body-required use its body holds" {
    var test_env = try TestEnv.init("Test",
        \\ignore = |_f| 0
        \\
        \\out = ignore(|v| Json.to_str(v))
    );
    defer test_env.deinit();

    try test_env.assertNoErrors();
}

test "an enclosing lambda's parameter pins a use a nested lambda's body holds" {
    var test_env = try TestEnv.init("Test",
        \\ignore = |_f| 0
        \\
        \\out = ignore(|v| ignore(|_w| Json.to_str(v)))
    );
    defer test_env.deinit();

    try test_env.assertNoErrors();
}

test "a lambda parameter pins a value dispatch derived outside the lambda" {
    var test_env = try TestEnv.init("Test",
        \\Foo(a) := [Bar(a), Baz].{
        \\    is_eq : _
        \\}
        \\
        \\combine : Foo(a), Foo(b), (a, b -> c) -> Foo(c)
        \\combine = |ma, mb, f|
        \\    match (ma, mb) {
        \\        (Bar(a), Bar(b)) => Bar(f(a, b))
        \\        _ => Baz
        \\    }
        \\
        \\same = combine(Baz, Baz, |a, b| a + b) == Baz
    );
    defer test_env.deinit();

    try test_env.assertNoErrors();
}
