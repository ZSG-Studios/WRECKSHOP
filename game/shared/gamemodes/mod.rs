use serde::Deserialize;

#[derive(Deserialize)]
pub(crate) struct GameMode {
    pub(crate) game_mode: String,
}
