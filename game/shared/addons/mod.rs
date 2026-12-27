use serde::Deserialize;

#[derive(Deserialize)]
pub(crate) struct Addon {
    pub(crate) id: String,
    pub(crate) version: String,
    pub(crate) language: String,
    pub(crate) shared: String,
    pub(crate) client: String,
    pub(crate) server: String,
}

#[derive(Deserialize)]
pub(crate) struct ModuleProfile {
    pub(crate) realm: String,
    pub(crate) module: String,
}
