//! Small JSON reader. Numbers retain their lexeme until the schema selects a type.
use crate::{Error, Result};
use std::collections::BTreeMap;

pub struct Value {
    pub byte: usize,
    pub kind: Kind,
}
pub struct Issue(pub usize, pub String);
impl From<Issue> for Error {
    fn from(Issue(byte, reason): Issue) -> Self {
        Self(format!("byte {byte}: {reason}"))
    }
}
pub type Checked<T> = std::result::Result<T, Issue>;
impl Value {
    pub fn issue(&self, reason: impl Into<String>) -> Issue {
        Issue(self.byte, reason.into())
    }
}
pub fn text(v: &Value) -> Checked<String> {
    if let Kind::Text(s) = &v.kind {
        if !s.is_empty() {
            return Ok(s.clone());
        }
    }
    Err(v.issue("expected nonempty string"))
}
pub fn bool_value(v: &Value) -> Checked<bool> {
    if let Kind::Bool(b) = v.kind {
        Ok(b)
    } else {
        Err(v.issue("expected boolean"))
    }
}
pub fn array(v: &Value) -> Checked<&[Value]> {
    if let Kind::Array(a) = &v.kind {
        Ok(a)
    } else {
        Err(v.issue("expected array"))
    }
}
pub fn number(v: &Value) -> Checked<f64> {
    if let Kind::Number(s) = &v.kind {
        if let Ok(n) = s.parse::<f64>() {
            if n.is_finite() {
                return Ok(n);
            }
        }
    }
    Err(v.issue("expected finite number"))
}
// Schema integers include 2.0 and 20e-1. Never round a decimal through f64.
pub fn uint(v: &Value) -> Checked<u16> {
    let Kind::Number(s) = &v.kind else {
        return Err(v.issue("expected UI16"));
    };
    let (mant, exp) = s.split_once(['e', 'E']).unwrap_or((s, "0"));
    let mant = mant.trim_start_matches('-');
    let (whole, frac) = mant.split_once('.').unwrap_or((mant, ""));
    let digits = format!("{whole}{frac}");
    let digits = digits.trim_start_matches('0');
    if digits.is_empty() {
        return Ok(0);
    }
    if s.starts_with('-') {
        return Err(v.issue("negative UI16"));
    }
    let exp = exp
        .parse::<i64>()
        .map_err(|_| v.issue("UI16 exponent out of range"))?;
    let core = digits.trim_end_matches('0');
    let zeros = exp
        .saturating_sub(frac.len() as i64)
        .saturating_add((digits.len() - core.len()) as i64);
    if !(0..=4).contains(&zeros) || core.len() > 5 {
        return Err(v.issue("fractional or out-of-range UI16"));
    }
    core.parse::<u16>()
        .ok()
        .and_then(|n| n.checked_mul(10u16.pow(zeros as u32)))
        .ok_or_else(|| v.issue("UI16 overflow"))
}
pub enum Kind {
    Null,
    Bool(bool),
    Number(String),
    Text(String),
    Array(Vec<Value>),
    Object(BTreeMap<String, Value>),
}
pub fn location(input: &[u8], byte: usize) -> (usize, usize) {
    let (mut line, mut column) = (1, 1);
    let mut cr = false;
    for &b in &input[..byte] {
        match b {
            b'\r' => {
                line += 1;
                column = 1;
            }
            b'\n' => {
                line += usize::from(!cr);
                column = 1;
            }
            _ if b & 0xc0 != 0x80 => column += 1,
            _ => (),
        }
        cr = b == b'\r';
    }
    (line, column)
}
pub fn parse(input: &str) -> Result<Value> {
    let mut p = Parser { input, pos: 0 };
    let value = p.value(0)?;
    p.space();
    if p.pos != input.len() {
        return p.fail("trailing input");
    }
    Ok(value)
}
struct Parser<'a> {
    input: &'a str,
    pos: usize,
}
impl Parser<'_> {
    fn error(&self, msg: &str) -> Error {
        let (line, col) = location(self.input.as_bytes(), self.pos);
        Error(format!("{line}:{col}: JSON byte {}: {msg}", self.pos))
    }
    fn fail<T>(&self, msg: &str) -> Result<T> {
        Err(self.error(msg))
    }
    fn peek(&self) -> Option<u8> {
        self.input.as_bytes().get(self.pos).copied()
    }
    fn space(&mut self) {
        while matches!(self.peek(), Some(b' ' | b'\t' | b'\n' | b'\r')) {
            self.pos += 1;
        }
    }
    fn eat(&mut self, b: u8) -> bool {
        if self.peek() == Some(b) {
            self.pos += 1;
            true
        } else {
            false
        }
    }
    fn word(&mut self, s: &str) -> bool {
        if self.input[self.pos..].starts_with(s) {
            self.pos += s.len();
            true
        } else {
            false
        }
    }
    fn value(&mut self, level: usize) -> Result<Value> {
        self.space();
        if level > 32 {
            return self.fail("nesting exceeds layer-tree schema");
        }
        let byte = self.pos;
        let kind = match self.peek() {
            Some(b'{') => {
                self.pos += 1;
                let mut map = BTreeMap::new();
                self.space();
                if !self.eat(b'}') {
                    loop {
                        self.space();
                        let key_byte = self.pos;
                        let key = self.string()?;
                        self.space();
                        if !self.eat(b':') {
                            return self.fail("expected colon");
                        }
                        if map.insert(key, self.value(level + 1)?).is_some() {
                            self.pos = key_byte;
                            return self.fail("duplicate key");
                        }
                        self.space();
                        if self.eat(b'}') {
                            break;
                        }
                        if !self.eat(b',') {
                            return self.fail("expected comma or }");
                        }
                    }
                }
                Kind::Object(map)
            }
            Some(b'[') => {
                self.pos += 1;
                let mut a = Vec::new();
                self.space();
                if !self.eat(b']') {
                    loop {
                        a.push(self.value(level + 1)?);
                        self.space();
                        if self.eat(b']') {
                            break;
                        }
                        if !self.eat(b',') {
                            return self.fail("expected comma or ]");
                        }
                    }
                }
                Kind::Array(a)
            }
            Some(b'"') => Kind::Text(self.string()?),
            Some(b'-' | b'0'..=b'9') => self.number()?,
            _ if self.word("true") => Kind::Bool(true),
            _ if self.word("false") => Kind::Bool(false),
            _ if self.word("null") => Kind::Null,
            _ => return self.fail("expected value"),
        };
        Ok(Value { byte, kind })
    }
    fn digits(&mut self) -> Result<()> {
        let start = self.pos;
        while matches!(self.peek(), Some(b'0'..=b'9')) {
            self.pos += 1;
        }
        if start == self.pos {
            self.fail("missing digits")
        } else {
            Ok(())
        }
    }
    fn number(&mut self) -> Result<Kind> {
        let start = self.pos;
        self.eat(b'-');
        if !self.eat(b'0') {
            self.digits()?;
        }
        if self.eat(b'.') {
            self.digits()?;
        }
        if self.eat(b'e') || self.eat(b'E') {
            if !self.eat(b'-') {
                self.eat(b'+');
            }
            self.digits()?;
        }
        Ok(Kind::Number(self.input[start..self.pos].to_owned()))
    }
    fn hex4(&mut self) -> Result<u32> {
        let mut v = 0;
        for _ in 0..4 {
            let d = self
                .peek()
                .and_then(|b| char::from(b).to_digit(16))
                .ok_or_else(|| self.error("invalid Unicode escape"))?;
            v = v * 16 + d;
            self.pos += 1;
        }
        Ok(v)
    }
    fn string(&mut self) -> Result<String> {
        if !self.eat(b'"') {
            return self.fail("expected string");
        }
        let mut s = String::new();
        loop {
            match self.peek() {
                Some(b'"') => {
                    self.pos += 1;
                    return Ok(s);
                }
                Some(b'\\') => {
                    self.pos += 1;
                    let esc = self.peek();
                    let escape_byte = self.pos;
                    self.pos += usize::from(esc.is_some());
                    s.push(match esc {
                        Some(b'"') => '"',
                        Some(b'\\') => '\\',
                        Some(b'/') => '/',
                        Some(b'b') => '\x08',
                        Some(b'f') => '\x0c',
                        Some(b'n') => '\n',
                        Some(b'r') => '\r',
                        Some(b't') => '\t',
                        Some(b'u') => {
                            let hex_start = self.pos;
                            let mut code = self.hex4()?;
                            if (0xd800..=0xdbff).contains(&code) {
                                if !self.word("\\u") {
                                    return self.fail("expected surrogate pair");
                                }
                                let low = self.hex4()?;
                                if !(0xdc00..=0xdfff).contains(&low) {
                                    self.pos -= 4;
                                    return self.fail("invalid low surrogate");
                                }
                                code = 0x10000 + ((code - 0xd800) << 10) + low - 0xdc00;
                            }
                            char::from_u32(code).ok_or_else(|| {
                                self.pos = hex_start;
                                self.error("invalid Unicode scalar")
                            })?
                        }
                        _ => {
                            self.pos = escape_byte;
                            return self.fail("invalid escape");
                        }
                    });
                }
                None | Some(0..=31) => {
                    return self.fail("unterminated string or control character")
                }
                _ => {
                    let ch = self.input[self.pos..].chars().next().unwrap();
                    self.pos += ch.len_utf8();
                    s.push(ch);
                }
            }
        }
    }
}
