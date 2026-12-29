//! Strict bounded reader of our own canonical public native capture rows only.
use std::collections::BTreeMap;
#[derive(Debug)]
enum V {
    Obj(BTreeMap<String, V>),
    Arr,
    Str(String),
    Num(String),
    Other,
}
struct Parser<'a> {
    b: &'a [u8],
    i: usize,
    nodes: usize,
}
impl Parser<'_> {
    fn ws(&mut self) {
        while self.i < self.b.len() && self.b[self.i].is_ascii_whitespace() {
            self.i += 1;
        }
    }
    fn string(&mut self) -> Result<String, String> {
        if self.b.get(self.i) != Some(&b'"') {
            return Err("native field is not a string".into());
        }
        self.i += 1;
        let start = self.i;
        while let Some(&v) = self.b.get(self.i) {
            if v == b'"' {
                let s = std::str::from_utf8(&self.b[start..self.i])
                    .map_err(|_| "native text encoding")?
                    .to_owned();
                self.i += 1;
                return Ok(s);
            }
            if !(32..127).contains(&v) || v == b'\\' {
                return Err("noncanonical native string".into());
            }
            self.i += 1;
        }
        Err("incomplete native string".into())
    }
    fn value(&mut self, depth: usize) -> Result<V, String> {
        self.ws();
        self.nodes += 1;
        if depth > 6 || self.nodes > 512 {
            return Err("native record bound exceeded".into());
        }
        match self.b.get(self.i).copied() {
            Some(b'{') => {
                self.i += 1;
                let mut obj = BTreeMap::new();
                self.ws();
                if self.b.get(self.i) == Some(&b'}') {
                    self.i += 1;
                    return Ok(V::Obj(obj));
                }
                loop {
                    self.ws();
                    let k = self.string()?;
                    self.ws();
                    if self.b.get(self.i) != Some(&b':') {
                        return Err("native field separator".into());
                    }
                    self.i += 1;
                    let v = self.value(depth + 1)?;
                    if obj.insert(k, v).is_some() {
                        return Err("duplicate native field".into());
                    }
                    self.ws();
                    match self.b.get(self.i) {
                        Some(b',') => self.i += 1,
                        Some(b'}') => {
                            self.i += 1;
                            return Ok(V::Obj(obj));
                        }
                        _ => return Err("native object terminator".into()),
                    }
                }
            }
            Some(b'[') => {
                self.i += 1;
                self.ws();
                if self.b.get(self.i) == Some(&b']') {
                    self.i += 1;
                    return Ok(V::Arr);
                }
                loop {
                    self.value(depth + 1)?;
                    self.ws();
                    match self.b.get(self.i) {
                        Some(b',') => self.i += 1,
                        Some(b']') => {
                            self.i += 1;
                            return Ok(V::Arr);
                        }
                        _ => return Err("native array terminator".into()),
                    }
                }
            }
            Some(b'"') => Ok(V::Str(self.string()?)),
            Some(b'-' | b'0'..=b'9') => {
                let start = self.i;
                if self.b[self.i] == b'-' {
                    self.i += 1;
                }
                let first = self.i;
                while self.b.get(self.i).is_some_and(u8::is_ascii_digit) {
                    self.i += 1;
                }
                if self.i == first || (self.i - first > 1 && self.b[first] == b'0') {
                    return Err("noncanonical native integer".into());
                }
                Ok(V::Num(
                    std::str::from_utf8(&self.b[start..self.i])
                        .map_err(|_| "native integer encoding")?
                        .to_owned(),
                ))
            }
            _ => {
                for token in [b"true".as_slice(), b"false".as_slice(), b"null".as_slice()] {
                    if self.b[self.i..].starts_with(token) {
                        self.i += token.len();
                        return Ok(V::Other);
                    }
                }
                Err("unsupported native value".into())
            }
        }
    }
}
fn object(bytes: &[u8]) -> Result<BTreeMap<String, V>, String> {
    let mut p = Parser {
        b: bytes,
        i: 0,
        nodes: 0,
    };
    let V::Obj(obj) = p.value(0)? else {
        return Err("native root is not an object".into());
    };
    p.ws();
    if p.i != bytes.len() {
        return Err("native trailing bytes".into());
    }
    Ok(obj)
}
fn number(obj: &BTreeMap<String, V>, name: &str) -> Option<u64> {
    match obj.get(name)? {
        V::Num(v) => v.parse().ok(),
        _ => None,
    }
}
fn text<'a>(obj: &'a BTreeMap<String, V>, name: &str) -> Option<&'a str> {
    match obj.get(name)? {
        V::Str(v) => Some(v),
        _ => None,
    }
}
pub(super) fn verify(
    header: &[u8],
    row: &[u8],
    source: crate::runtime::launch::gameplay::AnchorSource,
) -> Result<(), String> {
    let h = object(header)?;
    let r = object(row)?;
    if text(&h, "kind") != Some("authorityCapture")
        || number(&h, "schemaVersion") != Some(1)
        || number(&h, "runId") != Some(source.run.get())
        || number(&h, "sessionId") != Some(source.session.get())
        || number(&h, "process") != Some(source.host_process.get())
        || text(&r, "kind") != Some("laneCommit")
        || text(&r, "snapshotStatus") != Some("observed")
        || number(&r, "tick") != Some(source.tick.get())
        || number(&r, "sequence") != Some(source.source_sequence.get())
        || !matches!(r.get("snapshot"),Some(V::Obj(o))if number(o,"bodyId").is_some_and(|id|id>0))
    {
        return Err("retained native source differs".into());
    }
    Ok(())
}
#[cfg(test)]
mod tests {
    use super::*;

    use crate::runtime::launch::gameplay::AnchorSource;
    use std::num::NonZeroU64;

    fn assert_invalid_object(bytes: &[u8]) {
        assert!(object(bytes).is_err());
    }

    fn identity_fields() -> BTreeMap<String, V> {
        object(br#"{"id":9007199254740993,"negative":-1}"#).unwrap()
    }

    fn matched_native_row() -> (&'static [u8], &'static [u8], AnchorSource) {
        let nz = |v| NonZeroU64::new(v).unwrap();
        let source = AnchorSource {
            run: nz(1),
            session: nz(2),
            host_process: nz(3),
            worker_process: nz(4),
            tick: nz(10),
            source_sequence: nz(5),
        };
        let header =
            br#"{"kind":"authorityCapture","schemaVersion":1,"runId":1,"sessionId":2,"process":3}"#;
        let row = br#"{"kind":"laneCommit","sequence":5,"tick":10,"snapshot":{"bodyId":1,"positionMm":[0,0,0]},"snapshotStatus":"observed"}"#;
        assert!(verify(header, row, source).is_ok());
        (header, row, source)
    }

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_native/client-partial-nested-brace-and-duplicate-key-refuse.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_native/server-partial-nested-brace-and-duplicate-key-refuse.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_native/incompatible-client-partial-nested-brace-and-duplicate-key-refuse.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_native/client-integers-are-not-rounded-and-negative-identity-is-missing.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_native/server-integers-are-not-rounded-and-negative-identity-is-missing.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_native/incompatible-client-integers-are-not-rounded-and-negative-identity-is-missing.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_native/client-complete-same-host-native-row-matches-but-wrong-sequence-refuses.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_native/server-complete-same-host-native-row-matches-but-wrong-sequence-refuses.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_native/incompatible-client-complete-same-host-native-row-matches-but-wrong-sequence-refuses.rs");
}
