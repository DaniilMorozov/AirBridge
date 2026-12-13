//! An iPhone's own notifications and calls over Bluetooth (docs/protocol.md §17.1), the way a smartwatch gets them:
//! Apple Notification Center Service. This is the pure half: bytes in, bytes to write and §13 messages out, so the rest
//! of the app shows an iPhone's notification or call exactly like an Android phone's.

use serde_json::{json, Value};
use std::collections::{HashMap, VecDeque};

pub const SERVICE: &str = "7905f431-b5ce-4e99-a40f-4b1e122d00d0";
/// Notify: something was added, changed or removed (8 bytes).
pub const NOTIFICATION_SOURCE: &str = "9fbf120d-6301-42d9-8c58-25e699a21dbd";
/// Write: ask for details, press a button.
pub const CONTROL_POINT: &str = "69d1d8f3-45e1-49a8-9821-9bbdfdaad9d9";
/// Notify: the answers, in pieces.
pub const DATA_SOURCE: &str = "22eac6e9-24d6-4bb5-be44-b36ace7c7bfb";

const SILENT: u8 = 1;
const PREEXISTING: u8 = 1 << 2;
const POSITIVE: u8 = 1 << 3;
const NEGATIVE: u8 = 1 << 4;
const INCOMING_CALL: u8 = 1;
/// Sent by iOS 13 and later while a call is on; older lists call it reserved.
const ACTIVE_CALL: u8 = 12;

const MAX_TITLE: u16 = 200;
const MAX_TEXT: u16 = 2000;

#[derive(Debug, PartialEq)]
pub enum Out {
    /// Write this to the control point.
    Write(Vec<u8>),
    /// Handle this as if the iPhone had sent it (§13).
    Message(Value),
}

#[derive(Debug, Clone, PartialEq)]
enum Ask {
    Notification(u32),
    App(String),
}

#[derive(Default, Clone)]
struct Item {
    flags: u8,
    category: u8,
    attrs: HashMap<u8, String>,
    shown: bool,
}

#[derive(Default)]
pub struct Ancs {
    items: HashMap<u32, Item>,
    apps: HashMap<String, String>,
    waiting: VecDeque<Ask>,
    asked: Option<Ask>,
    buf: Vec<u8>,
    /// The iPhone's clock against UTC, to turn its local dates into times.
    pub utc_offset_ms: i64,
}

fn u32le(b: &[u8]) -> u32 {
    u32::from_le_bytes([b[0], b[1], b[2], b[3]])
}

/// "20261213T074500" (the phone's local time) as Unix ms.
fn date_ms(s: &str, offset_ms: i64) -> Option<i64> {
    let n = |a: usize, b: usize| s.get(a..b)?.parse::<i64>().ok();
    let (y, m, d, hh, mm, ss) = (n(0, 4)?, n(4, 6)?, n(6, 8)?, n(9, 11)?, n(11, 13)?, n(13, 15)?);
    // Days from the civil calendar (Howard Hinnant's algorithm).
    let y2 = if m <= 2 { y - 1 } else { y };
    let era = y2.div_euclid(400);
    let yoe = y2 - era * 400;
    let doy = (153 * (if m > 2 { m - 3 } else { m + 9 }) + 2) / 5 + d - 1;
    let days = era * 146_097 + yoe * 365 + yoe / 4 - yoe / 100 + doy - 719_468;
    Some((days * 86_400 + hh * 3600 + mm * 60 + ss) * 1000 - offset_ms)
}

fn category(c: u8) -> &'static str {
    match c {
        4 => "social",
        5 => "event",
        6 => "email",
        2 | 3 => "call",
        _ => "other",
    }
}

impl Ancs {
    /// What a freshly connected iPhone's source starts with: nothing known yet.
    pub fn hello() -> Vec<Value> {
        vec![json!({"t":"notif_state","notifs":true,"calls":true}), json!({"t":"notif_reset"})]
    }

    fn call_id(uid: u32) -> String {
        format!("iphone-{uid}")
    }

    fn key(uid: u32) -> String {
        format!("i{uid}")
    }

    /// The Notification Source characteristic changed.
    pub fn source(&mut self, b: &[u8]) -> Vec<Out> {
        if b.len() < 8 {
            return vec![];
        }
        let (event, flags, cat, uid) = (b[0], b[1], b[2], u32le(&b[4..8]));
        match event {
            0 | 1 => {
                let item = self.items.entry(uid).or_default();
                (item.flags, item.category) = (flags, cat);
                let ask = Ask::Notification(uid);
                if !self.waiting.contains(&ask) {
                    self.waiting.push_back(ask);
                }
                self.next().into_iter().collect()
            }
            2 => {
                self.waiting.retain(|a| *a != Ask::Notification(uid));
                let Some(i) = self.items.remove(&uid) else { return vec![] };
                if !i.shown {
                    return vec![];
                }
                vec![Out::Message(if matches!(i.category, INCOMING_CALL | ACTIVE_CALL) {
                    json!({"t":"call_state","id":Self::call_id(uid),"state":"ended","muted":false,"speaker":false,"can":[]})
                } else {
                    json!({"t":"notif_remove","key":Self::key(uid)})
                })]
            }
            _ => vec![],
        }
    }

    /// One question at a time: the answers carry no marker of their own end.
    fn next(&mut self) -> Option<Out> {
        if self.asked.is_some() {
            return None;
        }
        let ask = self.waiting.pop_front()?;
        self.buf.clear();
        let w = match &ask {
            Ask::Notification(uid) => {
                let mut w = vec![0u8];
                w.extend(uid.to_le_bytes());
                w.push(0);
                for (id, max) in [(1u8, MAX_TITLE), (2, MAX_TITLE), (3, MAX_TEXT)] {
                    w.push(id);
                    w.extend(max.to_le_bytes());
                }
                w.extend([5, 6, 7]);
                w
            }
            Ask::App(id) => {
                let mut w = vec![1u8];
                w.extend(id.as_bytes());
                w.extend([0, 0]);
                w
            }
        };
        self.asked = Some(ask);
        Some(Out::Write(w))
    }

    /// The iPhone refused the last question (a notification that is already gone): go on with the next.
    pub fn refused(&mut self) -> Vec<Out> {
        self.asked = None;
        self.next().into_iter().collect()
    }

    /// The Data Source characteristic changed: another piece of the answer.
    pub fn data(&mut self, b: &[u8], now_ms: i64) -> Vec<Out> {
        self.buf.extend_from_slice(b);
        let Some(ask) = self.asked.clone() else {
            self.buf.clear();
            return vec![];
        };
        let mut out = vec![];
        match &ask {
            Ask::Notification(uid) => {
                // Command 0, the uid, then seven attributes of (id, length, text).
                let Some(attrs) = self.buf.get(5..).and_then(|r| attributes(r, 7)) else { return vec![] };
                if self.buf[0] != 0 || u32le(&self.buf[1..5]) != *uid {
                    return self.refused();
                }
                if let Some(i) = self.items.get_mut(uid) {
                    i.attrs = attrs;
                    let app = i.attrs.get(&0).cloned().unwrap_or_default();
                    if self.apps.contains_key(&app) || app.is_empty() {
                        out.extend(self.show(*uid, now_ms));
                    } else if !self.waiting.contains(&Ask::App(app.clone())) {
                        self.waiting.push_front(Ask::App(app));
                    }
                }
            }
            Ask::App(id) => {
                let head = 1 + id.len() + 1;
                let Some(attrs) = self.buf.get(head..).and_then(|r| attributes(r, 1)) else { return vec![] };
                self.apps.insert(id.clone(), attrs.get(&0).cloned().unwrap_or_default());
                let uids: Vec<u32> = self.items.iter().filter(|(_, i)| !i.shown && i.attrs.get(&0) == Some(id)).map(|(u, _)| *u).collect();
                for u in uids {
                    out.extend(self.show(u, now_ms));
                }
            }
        }
        self.asked = None;
        out.extend(self.next());
        out
    }

    fn show(&mut self, uid: u32, now_ms: i64) -> Option<Out> {
        let offset = self.utc_offset_ms;
        let i = self.items.get_mut(&uid)?;
        let first = !i.shown;
        let g = |k: u8| i.attrs.get(&k).map(|s| s.trim()).unwrap_or("");
        let (app, title, sub, text) = (g(0), g(1), g(2), g(3));
        // AirBridge's own banners on the iPhone came from this or another computer: never back again.
        if app.to_lowercase().starts_with("com.shazan.airbridge") {
            return None;
        }
        let msg = match i.category {
            INCOMING_CALL => {
                let mut can = vec![];
                if i.flags & POSITIVE != 0 {
                    can.push("answer");
                }
                if i.flags & NEGATIVE != 0 {
                    can.push("decline");
                }
                json!({"t":"call_state","id":Self::call_id(uid),"state":"ringing","name":title,"muted":false,"speaker":false,"can":can})
            }
            ACTIVE_CALL => {
                let can: Vec<&str> = if i.flags & NEGATIVE != 0 { vec!["end"] } else { vec![] };
                json!({"t":"call_state","id":Self::call_id(uid),"state":"active","name":title,"since":now_ms,"muted":false,"speaker":false,"can":can})
            }
            c => {
                let name = self.apps.get(app).filter(|n| !n.is_empty()).cloned().unwrap_or_else(|| app.rsplit('.').next().unwrap_or("").to_string());
                let body = if sub.is_empty() { text.to_string() } else if text.is_empty() { sub.to_string() } else { format!("{sub}\n{text}") };
                let mut m = json!({"t":"notif_post","key":Self::key(uid),"pkg":app,"app":name,"title":title,"text":body,
                    "ts":date_ms(g(5), offset).unwrap_or(now_ms),"cat":category(c),"reply":false,
                    "alert": first && i.flags & (SILENT | PREEXISTING) == 0});
                let yes = g(6);
                if i.flags & POSITIVE != 0 && !yes.is_empty() {
                    m["acts"] = json!([{"i":0,"label":yes}]);
                }
                m
            }
        };
        i.shown = true;
        Some(Out::Message(msg))
    }

    /// A command this computer's user gave (§13.2, §13.3), as what to write to the iPhone and what to answer.
    pub fn command(&mut self, m: &Value) -> Vec<Out> {
        let s = |k: &str| m.get(k).and_then(|v| v.as_str()).unwrap_or("");
        let uid = |p: &str, v: &str| v.strip_prefix(p).and_then(|n| n.parse::<u32>().ok()).filter(|u| self.items.contains_key(u));
        let press = |uid: u32, positive: bool| {
            let mut w = vec![2u8];
            w.extend(uid.to_le_bytes());
            w.push(if positive { 0 } else { 1 });
            Out::Write(w)
        };
        match s("t") {
            "call_action" => {
                let (id, op) = (s("id").to_string(), s("op").to_string());
                let Some(u) = uid("iphone-", &id) else {
                    return vec![Out::Message(json!({"t":"call_result","id":id,"op":op,"ok":false,"reason":"no_call"}))];
                };
                match op.as_str() {
                    "answer" => vec![press(u, true)],
                    "decline" | "end" => vec![press(u, false)],
                    _ => vec![Out::Message(json!({"t":"call_result","id":id,"op":op,"ok":false,"reason":"failed"}))],
                }
            }
            "notif_dismiss" => uid("i", s("key")).filter(|u| self.items[u].flags & NEGATIVE != 0).map(|u| vec![press(u, false)]).unwrap_or_default(),
            "notif_action" => uid("i", s("key")).map(|u| vec![press(u, true)]).unwrap_or_default(),
            _ => vec![],
        }
    }
}

/// `n` attributes of (id, u16 length, text); None while the answer is incomplete.
fn attributes(mut r: &[u8], n: usize) -> Option<HashMap<u8, String>> {
    let mut out = HashMap::new();
    for _ in 0..n {
        let len = u16::from_le_bytes([*r.get(1)?, *r.get(2)?]) as usize;
        let text = r.get(3..3 + len)?;
        out.insert(r[0], String::from_utf8_lossy(text).into_owned());
        r = &r[3 + len..];
    }
    Some(out)
}

#[cfg(test)]
mod tests {
    use super::*;

    fn answer(uid: u32, attrs: [&str; 7]) -> Vec<u8> {
        let mut b = vec![0u8];
        b.extend(uid.to_le_bytes());
        for (id, t) in [0u8, 1, 2, 3, 5, 6, 7].iter().zip(attrs) {
            b.push(*id);
            b.extend((t.len() as u16).to_le_bytes());
            b.extend(t.as_bytes());
        }
        b
    }

    fn app_answer(id: &str, name: &str) -> Vec<u8> {
        let mut b = vec![1u8];
        b.extend(id.as_bytes());
        b.extend([0, 0]);
        b.extend((name.len() as u16).to_le_bytes());
        b.extend(name.as_bytes());
        b
    }

    fn msg(o: &[Out]) -> &Value {
        o.iter().find_map(|x| if let Out::Message(m) = x { Some(m) } else { None }).expect("a message")
    }

    #[test]
    fn a_message_arrives_in_pieces_with_its_app_name() {
        let mut a = Ancs { utc_offset_ms: 19_800_000, ..Default::default() };
        let o = a.source(&[0, 1 << 4, 4, 1, 7, 0, 0, 0]);
        assert_eq!(o, vec![Out::Write(vec![0, 7, 0, 0, 0, 0, 1, 200, 0, 2, 200, 0, 3, 0xD0, 7, 5, 6, 7])]);
        let full = answer(7, ["net.whatsapp.WhatsApp", "Asha", "", "See you at 6", "20261213T074500", "", "Clear"]);
        assert!(a.data(&full[..20], 0).is_empty());
        let o = a.data(&full[20..], 0);
        assert!(matches!(&o[..], [Out::Write(w)] if w[0] == 1 && w.ends_with(&[0, 0])), "asks for the app's name first");
        let o = a.data(&app_answer("net.whatsapp.WhatsApp", "WhatsApp"), 0);
        let m = msg(&o);
        assert_eq!((m["t"].as_str(), m["app"].as_str(), m["title"].as_str(), m["text"].as_str()), (Some("notif_post"), Some("WhatsApp"), Some("Asha"), Some("See you at 6")));
        assert_eq!(m["ts"], 1_797_128_100_000i64, "07:45 in India");
        assert_eq!(m["alert"], true);
        assert_eq!(msg(&a.source(&[2, 0, 4, 0, 7, 0, 0, 0]))["t"], "notif_remove");
    }

    #[test]
    fn a_call_rings_is_answered_and_ends() {
        let mut a = Ancs::default();
        a.source(&[0, POSITIVE | NEGATIVE, INCOMING_CALL, 1, 9, 0, 0, 0]);
        a.data(&answer(9, ["com.apple.mobilephone", "Riya", "", "Incoming Call", "", "Answer", "Decline"]), 0);
        let o = a.data(&app_answer("com.apple.mobilephone", "Phone"), 0);
        let m = msg(&o).clone();
        assert_eq!((m["state"].as_str(), m["name"].as_str()), (Some("ringing"), Some("Riya")));
        assert_eq!(m["can"], json!(["answer", "decline"]));
        let act = |op: &str| json!({"t":"call_action","id":m["id"],"op":op});
        assert_eq!(a.command(&act("answer")), vec![Out::Write(vec![2, 9, 0, 0, 0, 0])]);
        assert_eq!(a.command(&act("decline")), vec![Out::Write(vec![2, 9, 0, 0, 0, 1])]);
        assert_eq!(msg(&a.source(&[2, 0, 1, 0, 9, 0, 0, 0]))["state"], "ended");
        assert_eq!(msg(&a.command(&act("answer")))["reason"], "no_call", "a late click never answers another call");
    }

    #[test]
    fn old_ones_stay_quiet_and_our_own_never_echo() {
        let mut a = Ancs::default();
        a.source(&[0, PREEXISTING, 0, 1, 1, 0, 0, 0]);
        assert!(a.source(&[0, 0, 0, 2, 2, 0, 0, 0]).is_empty(), "one question at a time");
        a.data(&answer(1, ["com.x", "T", "", "B", "", "", ""]), 5);
        let o = a.data(&app_answer("com.x", "X"), 5);
        assert_eq!(msg(&o)["alert"], false);
        assert!(matches!(o.last(), Some(Out::Write(w)) if w[1] == 2), "then the next");
        a.data(&answer(2, ["com.shazan.AirBridge.iOS", "Copied on Mac", "", "hi", "", "", ""]), 5);
        let o = a.data(&app_answer("com.shazan.AirBridge.iOS", "AirBridge"), 5);
        assert!(!o.iter().any(|x| matches!(x, Out::Message(_))));
        assert!(a.source(&[2, 0, 0, 0, 2, 0, 0, 0]).is_empty(), "never shown, so nothing to remove");
    }
}
