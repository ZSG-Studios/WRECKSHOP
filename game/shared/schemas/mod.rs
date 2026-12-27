pub(crate) fn parse<T: serde::de::DeserializeOwned>(path: &str, source: &str) -> Result<T, String> {
    toml::from_str(source).map_err(|error| format!("{path}: {error}"))
}
