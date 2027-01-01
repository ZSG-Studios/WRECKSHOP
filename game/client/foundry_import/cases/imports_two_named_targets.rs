#[test]
fn imports_two_named_targets() {
    let result =
        import("stock/export 42/two-targets.glb", true).expect("load both morph targets");
    assert_eq!(result.path, "stock/export 42/two-targets.glb");
    assert!(result.warnings.is_empty(), "{:?}", result.warnings);
    assert_eq!(
        result.entries.iter().map(String::as_str).collect::<Vec<_>>(),
        [
            "scene 0 Some(\"Stock\") source_roots=[0]",
            "node 0 Some(\"Panel\") children=[] mesh=Some(0) skin=None",
            "mesh 0 Some(\"PanelMesh\") imported=\"PanelMesh\"",
            "primitive 0/0 material=None morphs=2/2",
            "morph 0/0/0 Some(\"Flex\")",
            "morph 0/0/1 Some(\"Twist\")",
        ]
    );
}
