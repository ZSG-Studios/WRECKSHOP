use serde::Deserialize;

#[derive(Deserialize)]
pub(crate) struct Experience {
    pub(crate) id: String,
    pub(crate) version: String,
    pub(crate) game_mode: String,
    pub(crate) addons: Vec<String>,
}

#[derive(Deserialize)]
pub(crate) struct RealmProfile {
    pub(crate) realm: String,
    pub(crate) addons: Vec<String>,
}
