use crate::Result;
use miniz_oxide::{
    deflate::compress_to_vec,
    inflate::{
        TINFLStatus,
        core::{DecompressorOxide, decompress, inflate_flags::TINFL_FLAG_USING_NON_WRAPPING_OUTPUT_BUF},
    },
};
use std::{collections::BTreeMap, str};

const LOCAL: u32 = 0x0403_4b50;
const CENTRAL: u32 = 0x0201_4b50;
const END: u32 = 0x0605_4b50;
const END_BYTES: usize = 22;
const VERSION: u16 = 20;
const UTF8: u16 = 1 << 11;
const DEFLATE: u16 = 8;
const PAGES: [&str; 4] = ["README.md", "repair.md", "review.md", "verification.md"];
// Bound both the file read by this codec and the aggregate expanded allocation.
const MAX_BYTES: usize = 128 * 1024 * 1024;
const MAX_MEMBERS: usize = 1000 * PAGES.len();

fn require(ok: bool, message: &str) -> Result<()> {
    if ok { Ok(()) } else { Err(message.to_owned()) }
}

fn issue(name: &str) -> Result<&str> {
    let (id, page) = name.split_once('/').ok_or("Invalid issue archive member")?;
    let digits = id.strip_prefix("WS-").ok_or("Invalid issue archive ID")?;
    require(
        digits.len() == 3 && digits.bytes().all(|b| b.is_ascii_digit()) && PAGES.contains(&page),
        "Invalid issue archive member",
    )?;
    Ok(id)
}

fn check_members(files: &BTreeMap<String, Vec<u8>>) -> Result<()> {
    require(files.len() <= MAX_MEMBERS, "Too many issue archive members")?;
    let mut counts = BTreeMap::<&str, usize>::new();
    for name in files.keys() {
        *counts.entry(issue(name)?).or_default() += 1;
    }
    require(counts.values().all(|&n| n == PAGES.len()), "Incomplete issue archive")
}

fn check_text(bytes: &[u8]) -> Result<()> {
    str::from_utf8(bytes).map_err(|_| "Issue archive member is not UTF-8")?;
    require(
        bytes.iter().all(|&b| b >= b' ' || matches!(b, b'\t' | b'\n' | b'\r')),
        "Issue archive member contains non-text bytes",
    )
}

fn add_size(total: usize, extra: usize) -> Result<usize> {
    let size = total.checked_add(extra).ok_or("Issue archive size overflow")?;
    require(size <= MAX_BYTES, "Issue archive exceeds size limit")?;
    Ok(size)
}

fn put16(out: &mut Vec<u8>, value: u16) {
    out.extend(value.to_le_bytes());
}

fn put32(out: &mut Vec<u8>, value: u32) {
    out.extend(value.to_le_bytes());
}

struct Reader<'a> {
    bytes: &'a [u8],
    offset: usize,
}

impl<'a> Reader<'a> {
    fn new(bytes: &'a [u8]) -> Self {
        Self { bytes, offset: 0 }
    }

    fn take(&mut self, len: usize) -> Result<&'a [u8]> {
        let end = self.offset.checked_add(len).ok_or("Issue ZIP offset overflow")?;
        let bytes = self.bytes.get(self.offset..end).ok_or("Truncated issue ZIP")?;
        self.offset = end;
        Ok(bytes)
    }

    fn u16(&mut self) -> Result<u16> {
        let bytes = self.take(2)?;
        Ok(u16::from_le_bytes([bytes[0], bytes[1]]))
    }

    fn u32(&mut self) -> Result<u32> {
        let bytes = self.take(4)?;
        Ok(u32::from_le_bytes([bytes[0], bytes[1], bytes[2], bytes[3]]))
    }

    fn expect_end(&self) -> Result<()> {
        require(self.offset == self.bytes.len(), "Unexpected bytes in issue ZIP")
    }
}

#[derive(PartialEq, Eq)]
struct Header {
    date: u16,
    crc: u32,
    packed: u32,
    plain: u32,
    name_len: u16,
}

impl Header {
    fn write(&self, out: &mut Vec<u8>) {
        for field in [VERSION, UTF8, DEFLATE, 0, self.date] {
            put16(out, field);
        }
        for field in [self.crc, self.packed, self.plain] {
            put32(out, field);
        }
        put16(out, self.name_len);
        put16(out, 0);
    }

    fn read(input: &mut Reader<'_>) -> Result<Self> {
        require(
            input.u16()? == VERSION && input.u16()? == UTF8 &&
                input.u16()? == DEFLATE && input.u16()? == 0,
            "Noncanonical issue ZIP member header",
        )?;
        let header = Self {
            date: input.u16()?,
            crc: input.u32()?,
            packed: input.u32()?,
            plain: input.u32()?,
            name_len: input.u16()?,
        };
        require(input.u16()? == 0, "Unexpected issue ZIP extra field")?;
        Ok(header)
    }
}

pub(super) fn encode(day: &str, files: &BTreeMap<String, Vec<u8>>) -> Result<Vec<u8>> {
    let date = super::date::dos(day)?;
    check_members(files)?;
    let mut total = 0;
    let mut out = Vec::new();
    let mut directory = Vec::new();
    for (name, contents) in files {
        total = add_size(total, contents.len())?;
        check_text(contents)?;
        let packed = compress_to_vec(contents, 6);
        let offset = out.len() as u32;
        // The size limits and fixed member names keep every field below ZIP32 limits.
        let header = Header {
            date,
            crc: crc32fast::hash(contents),
            packed: packed.len() as u32,
            plain: contents.len() as u32,
            name_len: name.len() as u16,
        };
        add_size(out.len(), 30 + name.len() + packed.len())?;
        put32(&mut out, LOCAL);
        header.write(&mut out);
        out.extend(name.as_bytes());
        out.extend(packed);

        put32(&mut directory, CENTRAL);
        put16(&mut directory, VERSION);
        header.write(&mut directory);
        // No comment, split disk, internal attributes, or external attributes.
        directory.extend([0; 10]);
        put32(&mut directory, offset);
        directory.extend(name.as_bytes());
    }
    add_size(out.len(), directory.len() + END_BYTES)?;
    let offset = out.len() as u32;
    let len = directory.len() as u32;
    out.extend(directory);
    put32(&mut out, END);
    for value in [0, 0, files.len() as u16, files.len() as u16] {
        put16(&mut out, value);
    }
    put32(&mut out, len);
    put32(&mut out, offset);
    put16(&mut out, 0);
    Ok(out)
}

fn check_date(bits: u16) -> Result<()> {
    let year = 1980 + (bits >> 9);
    let month = (bits >> 5) & 15;
    let day = bits & 31;
    super::date::validate(&format!("{year:04}-{month:02}-{day:02}"))
}

fn inflate(packed: &[u8], header: &Header) -> Result<Vec<u8>> {
    let len = header.plain as usize;
    // Allow one extra byte to distinguish stream completion from over-expansion.
    let mut text = vec![0; len + 1];
    let (status, consumed, written) = decompress(
        &mut DecompressorOxide::new(), packed, &mut text, 0, TINFL_FLAG_USING_NON_WRAPPING_OUTPUT_BUF,
    );
    require(
        status == TINFLStatus::Done && consumed == packed.len() && written == len,
        "Invalid issue ZIP deflate stream or length",
    )?;
    text.truncate(len);
    require(crc32fast::hash(&text) == header.crc, "Issue ZIP CRC mismatch")?;
    check_text(&text)?;
    Ok(text)
}

pub(super) fn decode(bytes: &[u8]) -> Result<BTreeMap<String, Vec<u8>>> {
    require((END_BYTES..=MAX_BYTES).contains(&bytes.len()), "Invalid issue ZIP size")?;
    let end_offset = bytes.len() - END_BYTES;
    let mut end = Reader::new(&bytes[end_offset..]);
    require(end.u32()? == END && end.u16()? == 0 && end.u16()? == 0, "Invalid issue ZIP footer")?;
    let count = end.u16()? as usize;
    require(end.u16()? as usize == count && count <= MAX_MEMBERS, "Invalid issue ZIP member count")?;
    let directory_len = end.u32()? as usize;
    let directory_offset = end.u32()? as usize;
    require(
        end.u16()? == 0 && directory_offset.checked_add(directory_len) == Some(end_offset),
        "Invalid issue ZIP directory range",
    )?;

    let mut local = Reader::new(&bytes[..directory_offset]);
    let mut directory = Reader::new(&bytes[directory_offset..end_offset]);
    let mut files = BTreeMap::<String, Vec<u8>>::new();
    let mut archive_date = None;
    let mut total = 0;
    for _ in 0..count {
        require(directory.u32()? == CENTRAL && directory.u16()? == VERSION, "Invalid issue ZIP directory entry")?;
        let header = Header::read(&mut directory)?;
        require(directory.take(10)? == [0; 10], "Unexpected issue ZIP directory fields")?;
        require(directory.u32()? as usize == local.offset, "Noncontiguous issue ZIP local member")?;
        let name_bytes = directory.take(header.name_len as usize)?;
        let name = str::from_utf8(name_bytes).map_err(|_| "Invalid issue ZIP member name")?;
        issue(name)?;
        require(
            files.last_key_value().is_none_or(|(previous, _)| previous.as_str() < name),
            "Unordered or duplicate issue ZIP member",
        )?;
        if let Some(date) = archive_date {
            require(date == header.date, "Mixed issue ZIP member dates")?;
        } else {
            check_date(header.date)?;
            archive_date = Some(header.date);
        }

        require(local.u32()? == LOCAL && Header::read(&mut local)? == header, "Mismatched issue ZIP local header")?;
        require(local.take(header.name_len as usize)? == name_bytes, "Mismatched issue ZIP member name")?;
        let packed = local.take(header.packed as usize)?;
        total = add_size(total, header.plain as usize)?;
        files.insert(name.to_owned(), inflate(packed, &header)?);
    }
    local.expect_end()?;
    directory.expect_end()?;
    check_members(&files)?;
    Ok(files)
}
