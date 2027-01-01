use crate::Result;
use std::time::{SystemTime, UNIX_EPOCH};

const FIRST_ZIP_YEAR: u16 = 1980;
const LAST_ZIP_YEAR: u16 = 2107;
const SECONDS_PER_DAY: u64 = 86_400;

fn leap_year(year: u16) -> bool {
    year % 4 == 0 && (year % 100 != 0 || year % 400 == 0)
}

fn month_days(year: u16, month: u16) -> Option<u16> {
    match month {
        1 | 3 | 5 | 7 | 8 | 10 | 12 => Some(31),
        4 | 6 | 9 | 11 => Some(30),
        2 => Some(if leap_year(year) { 29 } else { 28 }),
        _ => None,
    }
}

fn parse(day: &str) -> Result<(u16, u16, u16)> {
    let invalid = || format!("Invalid archive day {day:?}. Expected YYYY-MM-DD in 1980–2107");
    let bytes = day.as_bytes();
    if bytes.len() != 10
        || bytes[4] != b'-'
        || bytes[7] != b'-'
        || bytes[..4].iter().chain(&bytes[5..7]).chain(&bytes[8..]).any(|b| !b.is_ascii_digit())
    {
        return Err(invalid());
    }
    let year = day[..4].parse().map_err(|_| invalid())?;
    let month = day[5..7].parse().map_err(|_| invalid())?;
    let date = day[8..].parse().map_err(|_| invalid())?;
    if !(FIRST_ZIP_YEAR..=LAST_ZIP_YEAR).contains(&year)
        || !month_days(year, month).is_some_and(|last| (1..=last).contains(&date))
    {
        return Err(invalid());
    }
    Ok((year, month, date))
}

fn day_from_unix_days(mut days: u64) -> Result<String> {
    for year in 1970..=LAST_ZIP_YEAR {
        let year_days = if leap_year(year) { 366 } else { 365 };
        if days >= year_days {
            days -= year_days;
            continue;
        }
        if year < FIRST_ZIP_YEAR {
            break;
        }
        for month in 1..=12 {
            let length = u64::from(month_days(year, month).expect("valid calendar month"));
            if days < length {
                return Ok(format!("{year:04}-{month:02}-{:02}", days + 1));
            }
            days -= length;
        }
    }
    Err("Current UTC day is outside the ZIP date range (1980–2107)".into())
}

pub(crate) fn today() -> Result<String> {
    let elapsed = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map_err(|err| format!("Cannot determine current UTC archive day: {err}"))?;
    day_from_unix_days(elapsed.as_secs() / SECONDS_PER_DAY)
}

/// Checks the calendar date and refuses future archive days.
pub(crate) fn validate(day: &str) -> Result<()> {
    parse(day)?;
    if day > today()?.as_str() {
        return Err(format!("Archive day {day} is in the future"));
    }
    Ok(())
}

/// Encodes the calendar day in the ZIP date field. Time is a separate field.
pub(crate) fn dos(day: &str) -> Result<u16> {
    let (year, month, date) = parse(day)?;
    Ok(((year - FIRST_ZIP_YEAR) << 9) | (month << 5) | date)
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn zip_date_uses_exact_gregorian_bounds() {
        assert_eq!(dos("1980-01-01"), Ok(0x0021));
        assert_eq!(dos("2107-12-31"), Ok(0xff9f));
        assert!(dos("2000-02-29").is_ok());
        for day in [
            "1979-12-31", "2108-01-01", "2100-02-29", "2023-02-29", "2024-04-31",
            "2024-00-01", "2024-13-01", "2024-01-00", "2024-1-01", "2024-01-01 ",
            "２０２４-01-01",
        ] {
            assert!(dos(day).is_err(), "{day}");
        }
    }

    #[test]
    fn unix_days_map_to_utc_calendar_boundaries() {
        assert!(day_from_unix_days(3651).is_err());
        assert_eq!(day_from_unix_days(3652).unwrap(), "1980-01-01");
        assert_eq!(day_from_unix_days(11016).unwrap(), "2000-02-29");
        assert_eq!(day_from_unix_days(11017).unwrap(), "2000-03-01");
        assert!(day_from_unix_days(u64::MAX).is_err());
    }
}
