//! Fixed512-byte ordinary public gameplay fixture representation; no paths.
use super::fixture::*;
use crate::runtime::launch::gameplay::{AnchorSource, Mode, Proposal};
use std::num::NonZeroU64;
const SIZE: usize = 512;
pub(super) struct Record {
    pub selection: SelectionRecord,
    #[cfg(any(feature = "client", test))]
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
    Ok(Record {
        selection,
        #[cfg(any(feature = "client", test))]
        status,
    })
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
#[cfg(feature = "client")]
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

    // Literal wire offsets keep the fixture independent of the production writer.
    fn selection_bytes() -> [u8; SIZE] {
        fn words(bytes: &mut [u8; SIZE], start: usize, values: &[u64]) {
            for (index, value) in values.iter().enumerate() {
                let offset = start + index * 8;
                bytes[offset..offset + 8].copy_from_slice(&value.to_le_bytes());
            }
        }

        let mut bytes = [0; 512];
        bytes[..8].copy_from_slice(b"WSGTSEL1");
        words(&mut bytes, 8, &[1, 3, 0]); // schema, project schema, Zero
        words(&mut bytes, 32, &[1, 2, 3, 4]); // run, session, host, worker
        for (index, digest) in bytes[64..256].chunks_exact_mut(32).enumerate() {
            digest.fill((index + 1) as u8);
        }
        words(&mut bytes, 256, &[1]); // passive B
        let source = [1, 2, 3, 4, 10, 5];
        words(&mut bytes, 264, &source);
        words(&mut bytes, 312, &[3000, 3812, 3869]); // anchor, segment, final
        words(&mut bytes, 336, &source);
        words(&mut bytes, 384, &[40, 80]); // retained row offset and length
        bytes[400..432].fill(7);
        words(&mut bytes, 432, &[2700, 0]); // minimum lead, selection status
        bytes
    }

    fn check_empty_records() {
        let mut bytes = [0; 512];
        let framing = Some("gameplay record framing differs");
        assert_eq!(decode(&bytes, false).err().as_deref(), framing);
        bytes[..8].copy_from_slice(b"WSGTSEL1");
        assert_eq!(decode(&bytes, false).err().as_deref(), Some("zero gameplay identity"));
        bytes[511] = 1;
        assert_eq!(decode(&bytes, false).err().as_deref(), framing);
    }

    fn reject_changed_byte(mut bytes: [u8; SIZE], offset: usize, value: u8, reason: &str) {
        assert_ne!(bytes[offset], value);
        bytes[offset] = value;
        assert_eq!(decode(&bytes, false).err().as_deref(), Some(reason), "byte {offset}");
    }

    fn check_result_statuses(mut bytes: [u8; SIZE]) {
        bytes[..8].copy_from_slice(b"WSGTRES1");
        for status in 1_u64..=3 {
            bytes[440..448].copy_from_slice(&status.to_le_bytes());
            assert_eq!(decode(&bytes, true).unwrap().status, status);
        }
        for status in [0, 4, u64::MAX] {
            bytes[440..448].copy_from_slice(&status.to_le_bytes());
            assert_eq!(
                decode(&bytes, true).err().as_deref(),
                Some("gameplay result status differs"),
                "result status {status}"
            );
        }
    }

    fn check_selection_records() {
        let selection = selection_bytes();
        assert_eq!(decode(&selection, false).unwrap().status, 0);
        check_empty_records();

        let framing = "gameplay record framing differs";
        reject_changed_byte(selection, 0, 0, framing);
        for reserved in [448, 511] {
            reject_changed_byte(selection, reserved, 1, framing);
        }
        for identity in [32, 40, 48, 56] {
            reject_changed_byte(selection, identity, 0, "zero gameplay identity");
        }
        reject_changed_byte(selection, 440, 1, "gameplay result status differs");
        check_result_statuses(selection);
    }

    fn decode_integer(value: u64) -> u64 {
        let mut bytes = [0; 512];
        bytes[0..8].copy_from_slice(&value.to_le_bytes());
        u64_at(&bytes, &mut 0)
    }

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_wire/client-wrong-magic-reserved-status-and-zero-identity-refuse.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_wire/server-wrong-magic-reserved-status-and-zero-identity-refuse.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_wire/incompatible-client-wrong-magic-reserved-status-and-zero-identity-refuse.rs");

    #[cfg(all(feature = "client", not(feature = "test-incompatible-client")))]
    include!("cases/gameplay_wire/client-native-integer-decoding-is-exact-above-json-float-range.rs");
    #[cfg(feature = "server")]
    include!("cases/gameplay_wire/server-native-integer-decoding-is-exact-above-json-float-range.rs");
    #[cfg(feature = "test-incompatible-client")]
    include!("cases/gameplay_wire/incompatible-client-native-integer-decoding-is-exact-above-json-float-range.rs");
}
