//! FIT reading (Garmin, Wahoo, Coros, Suunto, …), as described in Garmin's FIT protocol. The
//! records become the same [`TcxActivity`] a TCX file gives, and are archived as TCX (see
//! [`super::tcx::write`]). `mobile/lib/providers/fit.dart` follows the same rules.

use chrono::{DateTime, Utc};

use super::tcx::{RawSample, TcxActivity};
use crate::error::{AppError, AppResult};

/// Seconds from the Unix epoch to 1989-12-31T00:00:00Z, where the times of FIT begin.
const EPOCH: i64 = 631_065_600;
/// Smaller times count from when the device was switched on.
const FIRST_DATE: i64 = 0x1000_0000;
/// Degrees per semicircle.
const DEGREES: f64 = 180.0 / 2_147_483_648.0;

// Numbers of messages and fields in the FIT profile.
const FILE_ID: u16 = 0;
const SPORT: u16 = 12;
const SESSION: u16 = 18;
const RECORD: u16 = 20;
const TIMESTAMP: u8 = 253;
const ACTIVITY_FILE: i64 = 4;

fn damaged() -> AppError {
    AppError::Invalid("damaged or incomplete FIT file".into())
}

/// The values of a message by their field number, without those that are not set.
struct Message {
    number: u16,
    values: Vec<(u8, i64)>,
}

impl Message {
    fn get(&self, field: u8) -> Option<i64> {
        self.values
            .iter()
            .find(|(number, _)| *number == field)
            .map(|(_, value)| *value)
    }
}

struct Field {
    number: u8,
    size: usize,
    base_type: u8,
}

/// How the messages of a local type are laid out.
struct Definition {
    number: u16,
    big_endian: bool,
    fields: Vec<Field>,
    /// Bytes of developer fields after the others.
    developer: usize,
}

struct Reader<'a>(&'a [u8]);

impl<'a> Reader<'a> {
    fn take(&mut self, count: usize) -> AppResult<&'a [u8]> {
        let (taken, rest) = self.0.split_at_checked(count).ok_or_else(damaged)?;
        self.0 = rest;
        Ok(taken)
    }

    fn byte(&mut self) -> AppResult<u8> {
        Ok(self.take(1)?[0])
    }
}

/// The first whole number in `bytes`; `None` for "not set" and for texts and fractions, which
/// nothing here needs.
fn number(bytes: &[u8], base_type: u8, big_endian: bool) -> Option<i64> {
    // Size, whether it has a sign, and whether 0 instead of the largest value means "not set".
    let (size, signed, zero) = match base_type & 0x1f {
        0x00 | 0x02 | 0x0d => (1, false, false),
        0x01 => (1, true, false),
        0x03 => (2, true, false),
        0x04 => (2, false, false),
        0x05 => (4, true, false),
        0x06 => (4, false, false),
        0x0a => (1, false, true),
        0x0b => (2, false, true),
        0x0c => (4, false, true),
        _ => return None,
    };
    let bytes = bytes.get(..size)?;
    let raw = if big_endian {
        bytes.iter().fold(0, |n, b| n << 8 | i64::from(*b))
    } else {
        bytes.iter().rev().fold(0, |n, b| n << 8 | i64::from(*b))
    };
    let bits = 8 * size;
    let unset = match (signed, zero) {
        (_, true) => 0,
        (true, _) => (1 << (bits - 1)) - 1,
        _ => (1 << bits) - 1,
    };
    if raw == unset {
        None
    } else if signed && raw >> (bits - 1) == 1 {
        Some(raw - (1 << bits))
    } else {
        Some(raw)
    }
}

/// The checksum of FIT (CRC-16/ARC).
fn checksum(bytes: &[u8]) -> u16 {
    bytes.iter().fold(0, |crc, byte| {
        (0..8).fold(crc ^ u16::from(*byte), |crc, _| {
            (crc >> 1) ^ if crc & 1 == 1 { 0xa001 } else { 0 }
        })
    })
}

/// All messages with a known layout. A file can have several FIT files one after the other.
fn messages(bytes: &[u8]) -> AppResult<Vec<Message>> {
    let mut all = Vec::new();
    let mut rest = bytes;
    while !rest.is_empty() {
        let size = usize::from(rest[0]);
        if size < 12 || rest.get(8..12) != Some(b".FIT") {
            return Err(if all.is_empty() {
                AppError::Invalid("not a FIT file".into())
            } else {
                damaged()
            });
        }
        let data = u32::from_le_bytes([rest[4], rest[5], rest[6], rest[7]]) as usize;
        let mut file = Reader(rest);
        let content = file.take(size + data)?;
        let crc = file.take(2)?;
        if checksum(content) != u16::from_le_bytes([crc[0], crc[1]]) {
            return Err(damaged());
        }
        rest = file.0;
        read_data(&content[size..], &mut all)?;
    }
    Ok(all)
}

fn read_data(data: &[u8], all: &mut Vec<Message>) -> AppResult<()> {
    let mut definitions: [Option<Definition>; 16] = Default::default();
    let mut last_time = None;
    let mut data = Reader(data);
    while !data.0.is_empty() {
        let header = data.byte()?;
        let is_compressed = header & 0x80 != 0;
        if !is_compressed && header & 0x40 != 0 {
            definitions[usize::from(header & 0x0f)] = Some(definition(&mut data, header)?);
            continue;
        }
        let local = if is_compressed {
            header >> 5 & 0x03
        } else {
            header & 0x0f
        };
        let layout = definitions[usize::from(local)]
            .as_ref()
            .ok_or_else(damaged)?;
        let mut values = Vec::new();
        for field in &layout.fields {
            let bytes = data.take(field.size)?;
            if let Some(value) = number(bytes, field.base_type, layout.big_endian) {
                values.push((field.number, value));
            }
        }
        data.take(layout.developer)?;
        let mut message = Message {
            number: layout.number,
            values,
        };
        if is_compressed && let Some(last) = last_time {
            // The last five bits of the time, which has gone on since the one before.
            let offset = i64::from(header & 0x1f);
            message
                .values
                .push((TIMESTAMP, last + ((offset - last) & 0x1f)));
        }
        last_time = message.get(TIMESTAMP).or(last_time);
        all.push(message);
    }
    Ok(())
}

fn definition(data: &mut Reader, header: u8) -> AppResult<Definition> {
    let start = data.take(5)?;
    let big_endian = start[1] == 1;
    let number = [start[2], start[3]];
    let fields = data
        .take(3 * usize::from(start[4]))?
        .chunks(3)
        .map(|field| Field {
            number: field[0],
            size: usize::from(field[1]),
            base_type: field[2],
        })
        .collect();
    let developer = if header & 0x20 == 0 {
        0
    } else {
        let count = usize::from(data.byte()?);
        let fields = data.take(3 * count)?;
        fields.chunks(3).map(|field| usize::from(field[1])).sum()
    };
    Ok(Definition {
        number: if big_endian {
            u16::from_be_bytes(number)
        } else {
            u16::from_le_bytes(number)
        },
        big_endian,
        fields,
        developer,
    })
}

/// TCX sport for a sport of the FIT profile. Without one it is a run, as for GPX. One the app
/// has no view for keeps its number, for the message that it isn't supported.
fn sport(sport: Option<i64>, sub_sport: Option<i64>) -> String {
    match (sport, sub_sport) {
        (Some(1), Some(3)) => "Trailrun",
        (Some(1) | None, _) => "Running",
        (Some(2), _) => "Biking",
        (Some(21), _) => "E-Bike",
        (Some(11), _) => "Walking",
        (Some(17), _) => "Hike",
        (Some(0), _) => "Other",
        (Some(other), _) => return format!("FIT sport {other}"),
    }
    .into()
}

/// Reads every record with a time. As in a GPX file, a point without altitude takes the
/// previous one (0 before the first), so that every positioned point counts. Records of the same
/// second are one: some devices write the values of each sensor on their own.
pub fn parse(bytes: &[u8]) -> AppResult<TcxActivity> {
    let messages = messages(bytes)?;
    let first = |number| messages.iter().find(|m| m.number == number);
    if let Some(kind) = first(FILE_ID).and_then(|m| m.get(0))
        && kind != ACTIVITY_FILE
    {
        return Err(AppError::Invalid(
            "FIT file without a recorded activity, such as a planned route or workout".into(),
        ));
    }
    let mut samples: Vec<RawSample> = Vec::new();
    for record in messages.iter().filter(|m| m.number == RECORD) {
        let Some(time) = record
            .get(TIMESTAMP)
            .filter(|time| *time >= FIRST_DATE)
            .and_then(|time| DateTime::<Utc>::from_timestamp(EPOCH + time, 0))
        else {
            continue;
        };
        let scaled = |field, scale: f64| record.get(field).map(|value| value as f64 / scale);
        let position = record
            .get(0)
            .zip(record.get(1))
            .map(|(lat, lon)| (lat as f64 * DEGREES, lon as f64 * DEGREES));
        // The enhanced altitude first.
        let elevation = scaled(78, 5.0).or(scaled(2, 5.0)).map(|m| m - 500.0);
        if samples.last().is_none_or(|last| last.time != time) {
            samples.push(RawSample {
                time,
                position: None,
                elevation: None,
                heart_rate: None,
                cadence: None,
                power: None,
                distance: None,
            });
        }
        let sample = samples.last_mut().expect("one was just added");
        sample.position = sample.position.or(position);
        sample.elevation = sample.elevation.or(elevation);
        sample.heart_rate = sample.heart_rate.or(scaled(3, 1.0));
        sample.cadence = sample.cadence.or(scaled(4, 1.0));
        sample.power = sample.power.or(scaled(7, 1.0));
        sample.distance = sample.distance.or(scaled(5, 100.0));
    }
    if samples.is_empty() {
        return Err(AppError::Invalid("FIT file without a recording".into()));
    }
    let mut elevation = 0.0;
    for sample in &mut samples {
        elevation = sample.elevation.unwrap_or(elevation);
        if sample.position.is_some() {
            sample.elevation = Some(elevation);
        }
    }
    let kind = first(SESSION)
        .filter(|m| m.get(5).is_some())
        .map(|m| (m.get(5), m.get(6)))
        .or(first(SPORT).map(|m| (m.get(0), m.get(1))))
        .unwrap_or_default();
    Ok(TcxActivity::from_samples(sport(kind.0, kind.1), samples))
}

#[cfg(test)]
pub(crate) mod tests {
    use super::*;

    /// 2030-05-20T06:00:00Z.
    pub const START: u32 = 1_274_421_600;

    pub const ENUM: u8 = 0x00;
    pub const UINT8: u8 = 0x02;
    pub const UINT16: u8 = 0x84;
    pub const SINT32: u8 = 0x85;
    pub const UINT32: u8 = 0x86;

    /// A definition of `local` for the message `number` with `(field, size, base type)`.
    pub fn define(local: u8, number: u16, fields: &[(u8, u8, u8)]) -> Vec<u8> {
        let mut bytes = vec![0x40 | local, 0, 0];
        bytes.extend(number.to_le_bytes());
        bytes.push(fields.len() as u8);
        bytes.extend(fields.iter().flat_map(|(n, size, base)| [*n, *size, *base]));
        bytes
    }

    pub fn file(data: &[Vec<u8>]) -> Vec<u8> {
        let data = data.concat();
        let mut bytes = vec![12, 0x20, 0, 0];
        bytes.extend((data.len() as u32).to_le_bytes());
        bytes.extend(b".FIT");
        bytes.extend(data);
        bytes.extend(checksum(&bytes).to_le_bytes());
        bytes
    }

    fn message(local: u8, values: &[&[u8]]) -> Vec<u8> {
        [&[local], values.concat().as_slice()].concat()
    }

    fn kind(kind: u8) -> [Vec<u8>; 2] {
        [define(0, FILE_ID, &[(0, 1, ENUM)]), message(0, &[&[kind]])]
    }

    fn session(sport: u8, sub_sport: u8) -> [Vec<u8>; 2] {
        [
            define(2, SESSION, &[(5, 1, ENUM), (6, 1, ENUM)]),
            message(2, &[&[sport, sub_sport]]),
        ]
    }

    /// Records with a time and a heart rate, without GPS, `(seconds, bpm)`.
    pub fn indoor(sport: u8, records: &[(u32, u8)]) -> Vec<u8> {
        let mut data = kind(4).to_vec();
        data.push(define(
            1,
            RECORD,
            &[(253, 4, UINT32), (3, 1, UINT8), (5, 4, UINT32)],
        ));
        for (seconds, bpm) in records {
            data.push(message(
                1,
                &[
                    &(START + seconds).to_le_bytes(),
                    &[*bpm],
                    &(seconds * 300).to_le_bytes(),
                ],
            ));
        }
        data.extend(session(sport, 0xff));
        file(&data)
    }

    fn error(bytes: &[u8]) -> String {
        match parse(bytes) {
            Err(AppError::Invalid(reason)) => reason,
            other => panic!("expected an error, got {other:?}"),
        }
    }

    #[test]
    fn knows_the_checksum() {
        assert_eq!(checksum(b"123456789"), 0xbb3d);
    }

    #[test]
    fn reads_all_values_of_a_record() {
        let mut data = kind(4).to_vec();
        data.push(define(
            1,
            RECORD,
            &[
                (253, 4, UINT32),
                (0, 4, SINT32),
                (1, 4, SINT32),
                (2, 2, UINT16),
                (3, 1, UINT8),
                (4, 1, UINT8),
                (5, 4, UINT32),
                (7, 2, UINT16),
            ],
        ));
        let record = |seconds: u32, altitude: u16, bpm: u8, cadence: u8, power: u16| {
            message(
                1,
                &[
                    &(START + seconds).to_le_bytes(),
                    &(1i32 << 29).to_le_bytes(),
                    &(-(1i32 << 28)).to_le_bytes(),
                    &altitude.to_le_bytes(),
                    &[bpm, cadence],
                    &1250u32.to_le_bytes(),
                    &power.to_le_bytes(),
                ],
            )
        };
        data.push(record(0, 0xffff, 0xff, 0xff, 0xffff));
        data.push(record(1, 2860, 120, 79, 210));
        data.push(record(2, 0xffff, 121, 80, 211));
        data.extend(session(1, 0));
        let activity = parse(&file(&data)).unwrap();
        assert_eq!(activity.sport, "Running");
        let [first, second, third] = &activity.points[..] else {
            panic!("expected three points");
        };
        assert_eq!(first.time.to_rfc3339(), "2030-05-20T06:00:00+00:00");
        assert_eq!((first.latitude, first.longitude), (45.0, -22.5));
        // Without a value before it, as in a GPX file.
        assert_eq!((first.elevation, first.heart_rate), (0.0, None));
        assert_eq!((first.cadence, first.power), (None, None));
        assert_eq!((second.elevation, second.heart_rate), (72.0, Some(120.0)));
        assert_eq!((second.cadence, second.power), (Some(79.0), Some(210.0)));
        assert_eq!((third.elevation, third.heart_rate), (72.0, Some(121.0)));
        assert_eq!(activity.samples[0].distance, Some(12.5));
    }

    #[test]
    fn a_point_without_gps_has_no_position_and_no_made_up_altitude() {
        let activity = parse(&indoor(1, &[(0, 100), (60, 0xff)])).unwrap();
        assert!(activity.points.is_empty());
        assert_eq!(activity.samples.len(), 2);
        assert_eq!(activity.samples[0].elevation, None);
        assert_eq!(activity.samples[1].heart_rate, None);
        assert_eq!(activity.samples[1].distance, Some(180.0));
    }

    #[test]
    fn skips_developer_fields_and_reads_big_endian() {
        let mut definition = vec![0x40 | 0x20 | 1, 0, 1, 0, RECORD as u8, 2];
        definition.extend([253, 4, UINT32, 78, 4, UINT32]);
        // Two developer fields of three and one bytes.
        definition.extend([2, 0, 3, 0, 1, 1, 0]);
        let record = message(
            1,
            &[&START.to_be_bytes(), &2860u32.to_be_bytes(), &[9, 9, 9, 9]],
        );
        let activity = parse(&file(&[definition, record.clone(), record])).unwrap();
        assert_eq!(activity.samples.len(), 1);
        assert_eq!(activity.samples[0].elevation, Some(72.0));
    }

    #[test]
    fn reads_compressed_times() {
        let short = |offset: u32, bpm| vec![0x80 | 1 << 5 | (offset & 0x1f) as u8, bpm];
        let activity = parse(&file(&[
            define(0, RECORD, &[(253, 4, UINT32), (3, 1, UINT8)]),
            define(1, RECORD, &[(3, 1, UINT8)]),
            message(0, &[&START.to_le_bytes(), &[100]]),
            short(START + 5, 101),
            // The five bits begin again.
            short(START + 30, 102),
            short(START + 40, 103),
        ]))
        .unwrap();
        let start = activity.samples[0].time;
        let seconds: Vec<i64> = activity
            .samples
            .iter()
            .map(|s| (s.time - start).num_seconds())
            .collect();
        assert_eq!(seconds, [0, 5, 30, 40]);
    }

    #[test]
    fn puts_records_of_the_same_second_together() {
        let activity = parse(&file(&[
            define(0, RECORD, &[(253, 4, UINT32), (3, 1, UINT8)]),
            define(1, RECORD, &[(253, 4, UINT32), (7, 2, UINT16)]),
            message(0, &[&START.to_le_bytes(), &[100]]),
            message(1, &[&START.to_le_bytes(), &200u16.to_le_bytes()]),
        ]))
        .unwrap();
        let [sample] = &activity.samples[..] else {
            panic!("expected one sample");
        };
        assert_eq!(
            (sample.heart_rate, sample.power),
            (Some(100.0), Some(200.0))
        );
    }

    #[test]
    fn leaves_out_records_without_a_date() {
        let mut data = vec![define(0, RECORD, &[(253, 4, UINT32)])];
        for time in [u32::MAX, 300, START] {
            data.push(message(0, &[&time.to_le_bytes()]));
        }
        assert_eq!(parse(&file(&data)).unwrap().samples.len(), 1);
        data.pop();
        assert_eq!(error(&file(&data)), "FIT file without a recording");
    }

    #[test]
    fn reads_files_one_after_the_other() {
        let both = [indoor(2, &[(0, 100)]), indoor(1, &[(9, 101)])].concat();
        let activity = parse(&both).unwrap();
        assert_eq!(activity.samples.len(), 2);
        // The first one says what it is.
        assert_eq!(activity.sport, "Biking");
    }

    #[test]
    fn maps_sports() {
        assert_eq!(sport(Some(1), Some(3)), "Trailrun");
        assert_eq!(sport(Some(1), Some(1)), "Running");
        assert_eq!(sport(None, None), "Running");
        assert_eq!(sport(Some(2), Some(8)), "Biking");
        assert_eq!(sport(Some(21), None), "E-Bike");
        assert_eq!(sport(Some(11), None), "Walking");
        assert_eq!(sport(Some(17), None), "Hike");
        assert_eq!(sport(Some(0), None), "Other");
        assert_eq!(sport(Some(5), Some(17)), "FIT sport 5");
    }

    #[test]
    fn takes_the_sport_message_without_a_session() {
        let record = define(1, RECORD, &[(253, 4, UINT32)]);
        let activity = parse(&file(&[
            define(0, SPORT, &[(0, 1, ENUM), (1, 1, ENUM)]),
            message(0, &[&[17, 0]]),
            record,
            message(1, &[&START.to_le_bytes()]),
        ]))
        .unwrap();
        assert_eq!(activity.sport, "Hike");
    }

    #[test]
    fn rejects_what_is_no_recording() {
        assert_eq!(error(b""), "FIT file without a recording");
        assert_eq!(error(b"<gpx/>"), "not a FIT file");
        assert_eq!(error(&[14, 0, 0]), "not a FIT file");
        // A course.
        assert!(error(&file(&kind(6))).contains("planned route"));
        assert_eq!(error(&file(&kind(4))), "FIT file without a recording");
    }

    #[test]
    fn rejects_damaged_files() {
        let good = indoor(1, &[(0, 100), (1, 101)]);
        for end in [13, good.len() / 2, good.len() - 1] {
            assert_eq!(error(&good[..end]), "damaged or incomplete FIT file");
        }
        let mut changed = good.clone();
        changed[40] ^= 1;
        assert_eq!(error(&changed), "damaged or incomplete FIT file");
        assert_eq!(
            error(&[good, b"rest".to_vec()].concat()),
            "damaged or incomplete FIT file"
        );
        // A message nobody described.
        assert_eq!(
            error(&file(&[vec![3, 1, 2]])),
            "damaged or incomplete FIT file"
        );
    }
}
