use anyhow::{Context, Result, ensure};
use serde::de::{self, Deserialize, Deserializer, Visitor, MapAccess, SeqAccess};
use serde_json::{Map, Number, Value};
use sha2::{Digest, Sha256};
use std::{fmt, fs, path::Path};

pub fn text<'a>(row: &'a Value, key: &str) -> Result<&'a str> {
    row[key].as_str().filter(|v| !v.trim().is_empty()).with_context(|| format!("missing {key}"))
}

pub fn number(row: &Value, key: &str) -> Result<u64> {
    row[key].as_u64().with_context(|| format!("{key} requires an in-range integer"))
}

pub fn digest(bytes: &[u8]) -> String {
    const HEX: &[u8; 16] = b"0123456789ABCDEF";
    let digest = Sha256::digest(bytes);
    let mut encoded = String::with_capacity(digest.len() * 2);
    for &byte in digest.iter() {
        encoded.push(char::from(HEX[usize::from(byte >> 4)]));
        encoded.push(char::from(HEX[usize::from(byte & 0x0F)]));
    }
    encoded
}

pub fn file(path: &Path) -> Result<Value> {
    parse(&fs::read_to_string(path)?).with_context(|| format!("reading {}", path.display()))
}

pub fn parse(line: &str) -> Result<Value> {
    let value = serde_json::from_str::<Record>(line)?.0;
    ensure!(value.is_object(), "expected a single object");
    Ok(value)
}

// Keep integer counters exact. Reject a second field instead of allowing a
// later value to shadow an earlier identity, footer or probe observation.
struct Record(Value);
impl<'de> Deserialize<'de> for Record {
    fn deserialize<D: Deserializer<'de>>(de: D) -> Result<Self, D::Error> {
        de.deserialize_any(Reader)
    }
}
struct Reader;
impl<'de> Visitor<'de> for Reader {
    type Value = Record;
    fn expecting(&self, f: &mut fmt::Formatter) -> fmt::Result { f.write_str("an observed JSON value") }
    fn visit_unit<E>(self) -> Result<Record,E> { Ok(Record(Value::Null)) }
    fn visit_bool<E>(self, v: bool) -> Result<Record,E> { Ok(Record(v.into())) }
    fn visit_i64<E>(self, v: i64) -> Result<Record,E> { Ok(Record(v.into())) }
    fn visit_u64<E>(self, v: u64) -> Result<Record,E> { Ok(Record(v.into())) }
    fn visit_f64<E: de::Error>(self, v: f64) -> Result<Record,E> {
        Ok(Record(Value::Number(Number::from_f64(v).ok_or_else(|| E::custom("nonfinite sample"))?)))
    }
    fn visit_str<E>(self, v: &str) -> Result<Record,E> { Ok(Record(v.into())) }
    fn visit_seq<A: SeqAccess<'de>>(self, mut a: A) -> Result<Record,A::Error> {
        let mut items = Vec::new();
        while let Some(Record(v)) = a.next_element()? { items.push(v); }
        Ok(Record(Value::Array(items)))
    }
    fn visit_map<A: MapAccess<'de>>(self, mut a: A) -> Result<Record,A::Error> {
        let mut map = Map::new();
        while let Some((k, Record(v))) = a.next_entry::<String,Record>()? {
            if map.insert(k,v).is_some() { return Err(de::Error::custom("duplicate JSON field")); }
        }
        Ok(Record(Value::Object(map)))
    }
}
