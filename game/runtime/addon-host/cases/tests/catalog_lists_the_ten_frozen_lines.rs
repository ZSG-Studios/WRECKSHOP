#[test]
fn catalog_lists_the_ten_frozen_lines() {
    assert_eq!(
        Catalog::builtin().unwrap().describe(None).unwrap(),
        "movement\n\
         movement-assemblyscript\n\
         movement-c\n\
         movement-c3\n\
         movement-cpp\n\
         movement-csharp\n\
         movement-luau\n\
         movement-odin\n\
         movement-rust\n\
         movement-zig"
    );
}
