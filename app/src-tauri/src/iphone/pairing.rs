//! The pairing itself, without network or storage: an iPhone asks, shows a six-digit code, and
//! the code is entered here. One request belongs to one code: it is valid for [`VALID_FOR`],
//! for at most [`MAX_TRIES`] entries, and gone once used. See ADR-0009 for the protocol.

use std::time::{Duration, Instant};

use aws_lc_rs::{digest, hkdf, hmac};

use super::spake2::{self, Exchange, Message, Role};
use crate::error::{AppError, AppResult};

pub const VALID_FOR: Duration = Duration::from_secs(5 * 60);
/// The iPhone sends one SPAKE2 message per try, as each is good for one exchange only.
pub const MAX_TRIES: usize = 3;
pub const CODE_LEN: usize = 6;

const IPHONE_NAME: &[u8] = b"runningmate iphone";
const MAC_NAME: &[u8] = b"runningmate mac ";

pub type Mac = [u8; 32];

/// What both sides derive from the exchanged key.
pub struct Keys {
    /// Proves to the Mac that the iPhone has the key, and the other way round.
    pub iphone_confirmation: Mac,
    pub mac_confirmation: Mac,
    /// Sent by the iPhone with every later request.
    pub token: [u8; 32],
}

impl Keys {
    fn derive(key: &spake2::Key, iphone: &Message, mac: &Message) -> Self {
        let secret = hkdf::Salt::new(hkdf::HKDF_SHA256, b"runningmate pairing v1").extract(key);
        let expand = |label: &str| {
            let mut out = [0; 32];
            secret
                .expand(&[label.as_bytes()], hkdf::HKDF_SHA256)
                .and_then(|okm| okm.fill(&mut out))
                .expect("32 bytes are a valid length for HKDF-SHA256");
            out
        };
        let confirm = |label: &str| {
            let key = hmac::Key::new(hmac::HMAC_SHA256, &expand(label));
            let tag = hmac::sign(&key, &[iphone.as_slice(), mac].concat());
            Mac::try_from(tag.as_ref()).expect("HMAC-SHA256 has 32 bytes")
        };
        Self {
            iphone_confirmation: confirm("iphone confirms"),
            mac_confirmation: confirm("mac confirms"),
            token: expand("token"),
        }
    }
}

/// SHA-256 of the certificate, part of the Mac's name in the exchange: someone in between with a
/// certificate of their own ends up with another key.
pub fn fingerprint(certificate: &[u8]) -> [u8; 32] {
    digest::digest(&digest::SHA256, certificate)
        .as_ref()
        .try_into()
        .expect("SHA-256 has 32 bytes")
}

fn mac_name(fingerprint: &[u8; 32]) -> Vec<u8> {
    [MAC_NAME, fingerprint].concat()
}

/// The Mac's side of one try.
fn answer(fingerprint: &[u8; 32], code: &str, iphone: &Message) -> AppResult<(Message, Keys)> {
    let (exchange, mine) = Exchange::start(Role::Mac, &mac_name(fingerprint), IPHONE_NAME, code)?;
    let keys = Keys::derive(&exchange.finish(iphone)?, iphone, &mine);
    Ok((mine, keys))
}

/// The Mac's answer to a try, for the iPhone to check.
#[derive(Clone, PartialEq, Debug)]
pub struct Answer {
    pub message: Message,
    pub confirmation: Mac,
}

struct Request {
    id: String,
    device: String,
    /// The iPhone's messages of the tries left; the first one belongs to the current try.
    tries: Vec<Message>,
    started: Instant,
    wrong_code: bool,
    /// Set once a code was entered, until the iPhone's confirmation arrives.
    answered: Option<(Answer, Keys)>,
}

/// Why the last code can't be used any more.
#[derive(Debug, Clone, Copy, PartialEq)]
pub enum Failure {
    TooManyTries,
    Expired,
}

/// What the dialog shows of a waiting iPhone.
#[derive(Debug, Clone, PartialEq)]
pub struct Waiting {
    pub id: String,
    pub device: String,
    /// A code was entered and the iPhone hasn't confirmed it yet.
    pub checking: bool,
    pub tries_left: usize,
    /// A code entered before was wrong.
    pub wrong_code: bool,
}

#[derive(Debug, PartialEq)]
pub enum Confirmed {
    /// The device name and its token.
    Paired(String, [u8; 32]),
    /// The code was wrong; the number of tries left.
    WrongCode(usize),
}

/// The request being worked on, if any.
#[derive(Default)]
pub struct Pairing {
    request: Option<Request>,
    failure: Option<Failure>,
}

/// No request with this ID: expired, used, given up or never made.
fn gone() -> AppError {
    AppError::NotFound("pairing request".into())
}

impl Pairing {
    /// An iPhone asks to be paired. A newer request replaces a waiting one, e.g. after "New code".
    pub fn begin(
        &mut self,
        id: String,
        device: &str,
        messages: Vec<Message>,
        now: Instant,
    ) -> AppResult<()> {
        if messages.is_empty() || messages.len() > MAX_TRIES {
            return Err(AppError::Invalid(format!(
                "1 to {MAX_TRIES} messages expected"
            )));
        }
        self.failure = None;
        self.request = Some(Request {
            id,
            device: device_name(device),
            tries: messages,
            started: now,
            wrong_code: false,
            answered: None,
        });
        Ok(())
    }

    fn drop_expired(&mut self, now: Instant) {
        if self
            .request
            .as_ref()
            .is_some_and(|r| now.duration_since(r.started) >= VALID_FOR)
        {
            self.request = None;
            self.failure = Some(Failure::Expired);
        }
    }

    fn request(&mut self, id: &str, now: Instant) -> AppResult<&mut Request> {
        self.drop_expired(now);
        self.request
            .as_mut()
            .filter(|r| r.id == id)
            .ok_or_else(gone)
    }

    pub fn waiting(&mut self, now: Instant) -> Option<Waiting> {
        self.drop_expired(now);
        self.request.as_ref().map(|r| Waiting {
            id: r.id.clone(),
            device: r.device.clone(),
            checking: r.answered.is_some(),
            tries_left: r.tries.len(),
            wrong_code: r.wrong_code,
        })
    }

    pub fn failure(&self) -> Option<Failure> {
        self.failure
    }

    /// The code entered for the request `id`. Whether it is right shows only when the iPhone
    /// confirms.
    pub fn enter_code(
        &mut self,
        id: &str,
        code: &str,
        fingerprint: &[u8; 32],
        now: Instant,
    ) -> AppResult<()> {
        if code.len() != CODE_LEN || !code.bytes().all(|b| b.is_ascii_digit()) {
            return Err(AppError::Invalid(format!("{CODE_LEN} digits expected")));
        }
        let request = self.request(id, now)?;
        if request.answered.is_some() {
            return Err(AppError::Invalid("a code is being checked".into()));
        }
        match answer(fingerprint, code, &request.tries[0]) {
            Ok((message, keys)) => {
                let confirmation = keys.mac_confirmation;
                request.answered = Some((
                    Answer {
                        message,
                        confirmation,
                    },
                    keys,
                ));
                Ok(())
            }
            // Not a SPAKE2 message: this device can't be paired.
            Err(e) => {
                self.request = None;
                Err(e)
            }
        }
    }

    /// What the iPhone asks for while it shows the code; `None` until one was entered here.
    pub fn answer(&mut self, id: &str, now: Instant) -> AppResult<Option<Answer>> {
        let request = self.request(id, now)?;
        Ok(request.answered.as_ref().map(|(answer, _)| answer.clone()))
    }

    /// The iPhone's proof that it has the same key. Ends the try, and with the right code or the
    /// last wrong one the request too.
    pub fn confirm(&mut self, id: &str, confirmation: &[u8], now: Instant) -> AppResult<Confirmed> {
        let request = self.request(id, now)?;
        let Some((_, keys)) = request.answered.take() else {
            return Err(AppError::Invalid("no code was entered yet".into()));
        };
        let right = aws_lc_rs::constant_time::verify_slices_are_equal(
            &keys.iphone_confirmation,
            confirmation,
        )
        .is_ok();
        if right {
            let device = request.device.clone();
            self.request = None;
            return Ok(Confirmed::Paired(device, keys.token));
        }
        request.tries.remove(0);
        request.wrong_code = true;
        let left = request.tries.len();
        if left == 0 {
            self.request = None;
            self.failure = Some(Failure::TooManyTries);
        }
        Ok(Confirmed::WrongCode(left))
    }
}

/// The name an iPhone gives itself, fit to be shown.
fn device_name(name: &str) -> String {
    let name: String = name
        .chars()
        .filter(|c| !c.is_control())
        .take(60)
        .collect::<String>()
        .trim()
        .into();
    if name.is_empty() {
        "iPhone".into()
    } else {
        name
    }
}

/// The iPhone's side, as #96 builds it.
#[cfg(test)]
pub mod iphone {
    use super::*;

    pub struct Phone {
        pub messages: Vec<Message>,
        exchanges: Vec<Exchange>,
    }

    impl Phone {
        /// Shows `code` after reaching the Mac with this certificate fingerprint.
        pub fn showing(code: &str, fingerprint: &[u8; 32]) -> Self {
            let (exchanges, messages) = (0..MAX_TRIES)
                .map(|_| {
                    Exchange::start(Role::Iphone, IPHONE_NAME, &mac_name(fingerprint), code)
                        .unwrap()
                })
                .unzip();
            Self {
                messages,
                exchanges,
            }
        }

        /// The keys of the next try.
        pub fn keys(&mut self, mac: &Message) -> Keys {
            let iphone = self.messages.remove(0);
            let key = self.exchanges.remove(0).finish(mac).unwrap();
            Keys::derive(&key, &iphone, mac)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::{iphone::Phone, *};

    const MAC: [u8; 32] = [7; 32];
    const CODE: &str = "482913";

    fn begun(phone: &Phone, now: Instant) -> Pairing {
        let mut pairing = Pairing::default();
        pairing
            .begin("a".into(), "Test phone", phone.messages.clone(), now)
            .unwrap();
        pairing
    }

    /// Enters `code` and lets the iPhone answer.
    fn try_code(
        pairing: &mut Pairing,
        phone: &mut Phone,
        code: &str,
        now: Instant,
    ) -> (Confirmed, Keys, Answer) {
        pairing.enter_code("a", code, &MAC, now).unwrap();
        let answer = pairing.answer("a", now).unwrap().unwrap();
        let keys = phone.keys(&answer.message);
        let confirmed = pairing
            .confirm("a", &keys.iphone_confirmation, now)
            .unwrap();
        (confirmed, keys, answer)
    }

    #[test]
    fn the_right_code_pairs_once() {
        let now = Instant::now();
        let mut phone = Phone::showing(CODE, &MAC);
        let mut pairing = begun(&phone, now);
        assert_eq!(pairing.answer("a", now).unwrap(), None);
        let (confirmed, keys, answer) = try_code(&mut pairing, &mut phone, CODE, now);
        assert_eq!(answer.confirmation, keys.mac_confirmation);
        assert_eq!(
            confirmed,
            Confirmed::Paired("Test phone".into(), keys.token)
        );
        // Used: neither the code nor the confirmation counts again.
        assert_eq!(pairing.waiting(now), None);
        assert_eq!(pairing.failure(), None);
        assert!(pairing.enter_code("a", CODE, &MAC, now).is_err());
        assert!(
            pairing
                .confirm("a", &keys.iphone_confirmation, now)
                .is_err()
        );
    }

    #[test]
    fn a_wrong_code_can_be_corrected_until_the_tries_are_used_up() {
        let now = Instant::now();
        let mut phone = Phone::showing(CODE, &MAC);
        let mut pairing = begun(&phone, now);
        let (confirmed, keys, answer) = try_code(&mut pairing, &mut phone, "482914", now);
        assert_eq!(confirmed, Confirmed::WrongCode(2));
        // The iPhone notices too.
        assert_ne!(answer.confirmation, keys.mac_confirmation);
        let waiting = pairing.waiting(now).unwrap();
        assert_eq!((waiting.checking, waiting.tries_left), (false, 2));
        assert!(waiting.wrong_code);
        assert!(matches!(
            try_code(&mut pairing, &mut phone, CODE, now).0,
            Confirmed::Paired(..)
        ));

        let mut phone = Phone::showing(CODE, &MAC);
        let mut pairing = begun(&phone, now);
        for left in [2, 1, 0] {
            let confirmed = try_code(&mut pairing, &mut phone, "000000", now).0;
            assert_eq!(confirmed, Confirmed::WrongCode(left));
        }
        assert_eq!(pairing.failure(), Some(Failure::TooManyTries));
        assert!(pairing.enter_code("a", CODE, &MAC, now).is_err());
        assert!(pairing.answer("a", now).is_err());
    }

    #[test]
    fn a_code_expires() {
        let start = Instant::now();
        let phone = Phone::showing(CODE, &MAC);
        let mut pairing = begun(&phone, start);
        let just = start + VALID_FOR - Duration::from_millis(1);
        assert!(pairing.waiting(just).is_some());
        // Entered in time, but confirmed too late.
        pairing.enter_code("a", CODE, &MAC, just).unwrap();
        let answer = pairing.answer("a", just).unwrap().unwrap();
        let mut phone = phone;
        let keys = phone.keys(&answer.message);
        let late = start + VALID_FOR;
        assert!(
            pairing
                .confirm("a", &keys.iphone_confirmation, late)
                .is_err()
        );
        assert_eq!(pairing.waiting(late), None);
        assert_eq!(pairing.failure(), Some(Failure::Expired));
        // A new request starts afresh.
        let phone = Phone::showing(CODE, &MAC);
        pairing
            .begin("b".into(), "x", phone.messages.clone(), late)
            .unwrap();
        assert_eq!(pairing.failure(), None);
        assert!(pairing.enter_code("a", CODE, &MAC, late).is_err());
        assert!(pairing.enter_code("b", CODE, &MAC, late).is_ok());
    }

    #[test]
    fn someone_in_between_gets_another_key() {
        let now = Instant::now();
        // The iPhone sees the certificate of whoever is in between.
        let mut phone = Phone::showing(CODE, &[8; 32]);
        let mut pairing = begun(&phone, now);
        let (confirmed, keys, answer) = try_code(&mut pairing, &mut phone, CODE, now);
        assert_eq!(confirmed, Confirmed::WrongCode(2));
        assert_ne!(answer.confirmation, keys.mac_confirmation);
    }

    #[test]
    fn nothing_is_confirmed_before_a_code_was_entered() {
        let now = Instant::now();
        let phone = Phone::showing(CODE, &MAC);
        let mut pairing = begun(&phone, now);
        assert!(pairing.confirm("a", &[0; 32], now).is_err());
        assert_eq!(pairing.waiting(now).unwrap().tries_left, MAX_TRIES);
    }

    #[test]
    fn only_six_digits_are_a_code_and_one_is_checked_at_a_time() {
        let now = Instant::now();
        let phone = Phone::showing(CODE, &MAC);
        let mut pairing = begun(&phone, now);
        for code in ["", "48291", "4829133", "48291a", "４８"] {
            assert!(pairing.enter_code("a", code, &MAC, now).is_err());
        }
        let waiting = pairing.waiting(now).unwrap();
        assert_eq!((waiting.checking, waiting.tries_left), (false, MAX_TRIES));
        assert!(!waiting.wrong_code);
        pairing.enter_code("a", CODE, &MAC, now).unwrap();
        assert!(pairing.waiting(now).unwrap().checking);
        assert!(pairing.enter_code("a", CODE, &MAC, now).is_err());
    }

    #[test]
    fn refuses_what_is_no_request() {
        let now = Instant::now();
        let mut pairing = Pairing::default();
        for count in [0, MAX_TRIES + 1] {
            let messages = vec![[1; 32]; count];
            assert!(pairing.begin("a".into(), "x", messages, now).is_err());
        }
        // 2 is not the y coordinate of a point on the curve.
        let mut no_point = [0; 32];
        no_point[0] = 2;
        pairing.begin("a".into(), "x", vec![no_point], now).unwrap();
        assert!(pairing.enter_code("a", CODE, &MAC, now).is_err());
        assert_eq!(pairing.waiting(now), None);
    }

    #[test]
    fn device_names_are_fit_to_be_shown() {
        assert_eq!(device_name(" My\u{7}\nphone "), "Myphone");
        assert_eq!(device_name(" \n"), "iPhone");
        assert_eq!(device_name(&"x".repeat(500)).len(), 60);
    }
}
