//! Fixed512-byte ordinary public gameplay fixture representation; no paths.
use super::fixture::*;
use crate::runtime::launch::gameplay::{AnchorSource, Mode, Proposal};
use std::num::NonZeroU64;
const SIZE: usize = 512;
pub(super) struct Record {
    pub selection: SelectionRecord,
    pub status: u64,
}
fn u64_at(bytes: &[u8; SIZE], n: &mut usize) -> u64 {
    let value = u64::from_le_bytes(bytes[*n..*n + 8].try_into().unwrap());
    *n += 8;
    value
}
fn hash_at(bytes: &[u8; SIZE], n: &mut usize) -> [u8; 32] {
    let h = bytes[*n..*n + 32].try_into().unwrap();
    *n += 32;
    h
}
fn source_at(bytes: &[u8; SIZE], n: &mut usize) -> Result<AnchorSource, String> {
    let mut nz = || {
        NonZeroU64::new(u64_at(bytes, n))
            .ok_or_else(|| "zero gameplay source coordinate".to_owned())
    };
    Ok(AnchorSource {
        run: nz()?,
        session: nz()?,
        host_process: nz()?,
        worker_process: nz()?,
        tick: nz()?,
        source_sequence: nz()?,
    })
}
pub(super) fn decode(bytes: &[u8; SIZE], result: bool) -> Result<Record, String> {
    let magic = if result { b"WSGTRES1" } else { b"WSGTSEL1" };
    if &bytes[..8] != magic || bytes[448..].iter().any(|v| *v != 0) {
        return Err("gameplay record framing differs".into());
    }
    let mut n = 8;
    let schema = u32::try_from(u64_at(bytes, &mut n)).map_err(|_| "record schema overflow")?;
    let project_schema =
        u32::try_from(u64_at(bytes, &mut n)).map_err(|_| "project schema overflow")?;
    let mode = match u64_at(bytes, &mut n) {
        0 => Mode::Zero,
        1 => Mode::Impaired,
        _ => return Err("unknown gameplay mode".into()),
    };
    let mut nz = || {
        NonZeroU64::new(u64_at(bytes, &mut n)).ok_or_else(|| "zero gameplay identity".to_owned())
    };
    let identity = HostIdentity {
        run: nz()?,
        session: nz()?,
        host_process: nz()?,
        worker_process: nz()?,
    };
    let scope = Scope {
        identity,
        project_schema,
        stage_sha256: hash_at(bytes, &mut n),
        host_sha256: hash_at(bytes, &mut n),
        client_sha256: hash_at(bytes, &mut n),
        incompatible_sha256: hash_at(bytes, &mut n),
        worker_sha256: hash_at(bytes, &mut n),
        script_a_sha256: hash_at(bytes, &mut n),
        passive_b: match u64_at(bytes, &mut n) {
            1 => true,
            _ => return Err("B is not passive".into()),
        },
    };
    let source = source_at(bytes, &mut n)?;
    let proposal = Proposal {
        mode,
        source,
        anchor_tick: u64_at(bytes, &mut n),
        segment_tick: u64_at(bytes, &mut n),
        final_tick: u64_at(bytes, &mut n),
    };
    let native = source_at(bytes, &mut n)?;
    let byte_offset = u64_at(bytes, &mut n);
    let byte_length = NonZeroU64::new(u64_at(bytes, &mut n)).ok_or("empty retained row")?;
    let row_sha256 = hash_at(bytes, &mut n);
    let minimum_lead = u64_at(bytes, &mut n);
    let status = u64_at(bytes, &mut n);
    if n != 448 || (!result && status != 0) || (result && !(1..=3).contains(&status)) {
        return Err("gameplay result status differs".into());
    }
    let selection = SelectionRecord {
        schema,
        scope,
        proposal,
        retained: NativeFact {
            source: native,
            byte_offset,
            byte_length,
            row_sha256,
        },
        minimum_lead,
    };
    // Typed validation against independently observed scope/native is mandatory later.
    Ok(Record { selection, status })
}
pub(super) fn receipt_bytes(
    selection_bytes: &[u8; SIZE],
    observed: ReceiptRecord,
) -> Result<[u8; SIZE], String> {
    let selection = decode(selection_bytes, false)?.selection;
    if observed.scope != selection.scope || observed.schema != RECORD_SCHEMA {
        return Err("actual Host result scope differs".into());
    }
    let status: u64 = match observed.value {
        ResultValue::Accepted(p) if p == selection.proposal => 1,
        ResultValue::HostRefused => 2,
        _ => 3,
    };
    let mut bytes = *selection_bytes;
    bytes[..8].copy_from_slice(b"WSGTRES1");
    bytes[440..448].copy_from_slice(&status.to_le_bytes());
    Ok(bytes)
}
pub(super) fn receipt(record: Record) -> ReceiptRecord {
    ReceiptRecord {
        schema: record.selection.schema,
        scope: record.selection.scope,
        value: match record.status {
            1 => ResultValue::Accepted(record.selection.proposal),
            2 => ResultValue::HostRefused,
            _ => ResultValue::BindingMismatch,
        },
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn wrong_magic_reserved_status_and_zero_identity_refuse() {
        let mut b = [0; 512];
        assert!(decode(&b, false).is_err());
        b[..8].copy_from_slice(b"WSGTSEL1");
        assert!(decode(&b, false).is_err());
        b[511] = 1;
        assert!(decode(&b, false).is_err());
    }
    #[test]
    fn native_integer_decoding_is_exact_above_json_float_range() {
        let mut b = [0; 512];
        let value = 9_007_199_254_740_993u64;
        b[0..8].copy_from_slice(&value.to_le_bytes());
        assert_eq!(u64_at(&b, &mut 0), value);
    }
}
