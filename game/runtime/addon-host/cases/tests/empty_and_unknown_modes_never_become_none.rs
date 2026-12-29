#[test]
fn empty_and_unknown_modes_never_become_none() {
    const MANIFEST: &str = "experiences/blank/experience.toml";
    const SHARED: &str = "experiences/blank/shared/profile.toml";
    let set = |packages: &Packages, mode: &str| {
        for path in [MANIFEST, SHARED] {
            packages.replace(path, "game_mode = \"none\"", mode);
        }
    };
    refuse("absent", "absent", "unknown experience absent", |_| {});
    refuse(
        "unknown-mode",
        "blank",
        "experience blank: unknown game mode arcade",
        |p| set(p, "game_mode = \"arcade\""),
    );
    refuse(
        "empty-mode",
        "blank",
        "experience blank: empty game mode",
        |p| set(p, "game_mode = \"\""),
    );
    refuse(
        "mode-mismatch",
        "blank",
        "experience blank: game mode none differs from shared profile movement",
        |p| p.replace(SHARED, "none", "movement"),
    );
    for reason in [MANIFEST, "missing field `game_mode`"] {
        refuse("missing-mode", "blank", reason, |p| {
            p.replace(MANIFEST, "game_mode = \"none\"\n", "");
        });
    }
}
