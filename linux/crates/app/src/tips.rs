//! Tips and shortcuts: what AirBridge can do and which keys do it, by what you want to do. The same topics as on Windows
//! (GuideWindow) and the Mac (Tips). It opens once by itself, on a new install, when another computer's pointer first comes here.

use crate::ui::{TipKeys, TipRow, TipsWindow};
use slint::{ComponentHandle, ModelRc, VecModel};
use std::cell::RefCell;

/// What it is, its keys, more about it, then the same for a Mac keyboard ("" = as the first, "-" = none).
/// Keys: "Ctrl C|Ctrl V" = either, "F1/F2" = one for each, spaces join keys pressed together.
struct Tip(&'static str, &'static str, &'static str, &'static str, &'static str);
struct Topic(&'static str, &'static str, &'static [Tip]);

const TOPICS: [Topic; 6] = [
    Topic(
        "One mouse, all devices",
        "Push the pointer firmly through the side of the screen where the other device sits. It carries on there, and from there on to the next one.",
        &[
            Tip("Come back", "", "Push back through the side you came in by.", "", ""),
            Tip("Come back from anywhere", "Esc Esc Esc", "Quickly, one after the other.", "", ""),
            Tip("Any keyboard works", "", "Went from another computer through this one to the phone? Both keyboards type on the phone. Move this computer's own mouse and its keyboard is back here.", "", ""),
            Tip("Choose the sides", "", "AirBridge › Displays. Two devices can share a side; pull the end of a tile to divide it.", "", ""),
            Tip("Hold on to things", "", "With the mouse button held the pointer stays, so a selection can go right up to the edge.", "", ""),
        ],
    ),
    Topic(
        "Your phone from this keyboard",
        "With the pointer on the phone, the keyboard is the phone's too. Tap a text field and just type.",
        &[
            Tip("Home", "Super", "Tap it on its own.", "⌘", "Tap the left one on its own."),
            Tip("Back", "Esc|Alt ←", "", "esc", ""),
            Tip("Open apps", "Super Tab", "", "⌫", "While you aren't typing. F3 works too."),
            Tip("The app before this one", "Alt Tab", "", "⌘ tab", ""),
            Tip("All apps", "Super S", "", "⌘ space", ""),
            Tip("Notifications", "Super N", "Again for quick settings, again to close.", "right⌘", "Again for quick settings, again to close."),
            Tip("Volume", "Vol−/Vol+", "This keyboard's own keys.", "F11/F12", "The keys in the top row."),
            Tip("Brightness", "Super F5/Super F6", "", "F1/F2", ""),
            Tip("Music: back, play, next", "Super F7/Super F8/Super F9", "Or this keyboard's own keys, if it has them.", "F7/F8/F9", "The keys in the top row."),
            Tip("Do Not Disturb", "Super F10", "", "F6", ""),
            Tip("Scroll, swipe pages", "", "Two fingers on the trackpad, or the wheel. Flick, and the phone glides on.", "-", "Two fingers on the trackpad, or the wheel. Flick, and the phone glides on."),
            Tip("Long press", "H", "While you aren't typing. Or the right mouse button.", "H", "While you aren't typing. Or the right mouse button."),
            Tip("Drag", "D", "While you aren't typing. Or hold the left mouse button.", "D", "While you aren't typing. Or hold the left mouse button."),
            Tip("Delete a word", "Ctrl ⌫", "", "⌥ ⌫", ""),
            Tip("Delete the line", "Shift Home ⌫", "", "⌘ ⌫", ""),
        ],
    ),
    Topic(
        "Copy here, paste there",
        "What you copy on one device is ready to paste on the others. It stays between your devices.",
        &[
            Tip("Text, pictures, files", "Ctrl C|Ctrl V", "Up to 25 MB for a picture, 100 MB for files.", "", ""),
            Tip("A part of the screen", "", "Take a screenshot to the clipboard here, paste it on the phone.", "", ""),
            Tip("From an Android phone by itself", "", "Switch on Typing & Clipboard in AirBridge on the phone.", "", ""),
            Tip("From an iPhone", "", "Open AirBridge on it, or use its keyboard or Back Tap.", "", ""),
            Tip("Keep something back", "", "AirBridge › Clipboard: text that fits a filter is never sent.", "", ""),
        ],
    ),
    Topic(
        "Send files",
        "Straight over your own Wi-Fi, at full speed, no size limit.",
        &[
            Tip("Drag them over", "", "Drag files through the side of the screen and let go on the other device.", "", ""),
            Tip("Drop shelf", "", "Start dragging files and a small target comes out to drop them on.", "", ""),
            Tip("To a device without AirBridge", "", "AirBridge › AirWeb shows a code. Any phone or computer opens it in its browser.", "", ""),
        ],
    ),
    Topic(
        "See a screen, take a call",
        "Other devices in a window on this computer.",
        &[
            Tip("The phone's screen", "", "AirBridge › Mirror phone. Click, type and scroll in it.", "", ""),
            Tip("Another computer's screen", "", "Click it in AirBridge, then Show Screen.", "", ""),
            Tip("Full screen", "F11", "Esc three times leaves it.", "", ""),
            Tip("Notifications", "", "Answer, reply or clear them here; they go from the phone too.", "", ""),
            Tip("Calls", "", "They ring here. Answer, decline or mute from the call window.", "", ""),
        ],
    ),
    Topic(
        "Look inside a file",
        "A quick look without opening an app.",
        &[
            Tip("Preview", "Space", "Select a file in Files (GNOME) or Nemo: pictures, PDF, video and text.", "", ""),
            Tip("The next file", "↑|↓", "The preview follows.", "", ""),
            Tip("Close it", "Space|Esc", "", "", ""),
        ],
    ),
];

fn keys(s: &str) -> Vec<TipKeys> {
    let (sep, parts): (&str, Vec<&str>) = if s.contains('|') { ("or", s.split('|').collect()) } else { ("·", s.split('/').collect()) };
    parts
        .iter()
        .filter(|p| !p.is_empty())
        .enumerate()
        .map(|(i, p)| TipKeys {
            sep: if i == 0 { "".into() } else if sep == "or" { crate::tr!("or").into() } else { sep.into() },
            keys: ModelRc::new(VecModel::from(p.split(' ').map(|k| if k == "right⌘" { crate::tr!("right {0}", "⌘").into() } else { k.into() }).collect::<Vec<slint::SharedString>>())),
        })
        .collect()
}

thread_local! {
    static OPEN: RefCell<Option<TipsWindow>> = const { RefCell::new(None) };
}

fn draw(w: &TipsWindow) {
    w.set_topics(ModelRc::new(VecModel::from(TOPICS.iter().map(|t| crate::tr!(t.0).into()).collect::<Vec<slint::SharedString>>())));
    let t = &TOPICS[(w.get_topic().max(0) as usize).min(TOPICS.len() - 1)];
    w.set_intro(crate::tr!(t.1).into());
    let two = t.2.iter().any(|x| !x.3.is_empty());
    w.set_two_keyboards(two);
    let mac = two && w.get_keyboard() == 1;
    let rows: Vec<TipRow> = t
        .2
        .iter()
        .map(|x| {
            let (k, more) = if mac && !x.3.is_empty() { (if x.3 == "-" { "" } else { x.3 }, x.4) } else { (x.1, x.2) };
            TipRow { what: crate::tr!(x.0).into(), more: if more.is_empty() { "".into() } else { crate::tr!(more).into() }, keys: ModelRc::new(VecModel::from(keys(k))) }
        })
        .collect();
    w.set_rows(ModelRc::new(VecModel::from(rows)));
}

/// Opens the window, or brings it forward. UI thread.
pub fn show() {
    if OPEN.with(|o| o.borrow().is_none()) {
        let Ok(w) = TipsWindow::new() else { return };
        crate::words!(w);
        let pic = |b: &'static [u8]| slint::Image::load_from_svg_data(b).unwrap_or_default();
        w.set_icons(ModelRc::new(VecModel::from(vec![
            pic(include_bytes!("../assets/displays.svg")),
            pic(include_bytes!("../assets/phone.svg")),
            pic(include_bytes!("../assets/filter.svg")),
            pic(include_bytes!("../assets/send.svg")),
            pic(include_bytes!("../assets/desktop.svg")),
            pic(include_bytes!("../assets/file.svg")),
        ])));
        let weak = w.as_weak();
        w.on_changed_topic(move || {
            if let Some(w) = weak.upgrade() {
                draw(&w);
            }
        });
        let weak = w.as_weak();
        crate::words::on_change(move || {
            if let Some(w) = weak.upgrade() {
                draw(&w);
            }
        });
        // The layout needs its colours and fonts once before the first picture: closing hides it, and the next opening is at once.
        OPEN.with(|o| *o.borrow_mut() = Some(w));
    }
    OPEN.with(|o| {
        if let Some(w) = o.borrow().as_ref() {
            draw(w);
            let _ = w.show();
            w.window().set_minimized(false);
        }
    });
}

/// Another computer's pointer came here: on a new install the tips open once by themselves. Never after an update, and only once over all.
pub fn first_time() {
    let dir = net::store::default_dir();
    let mut s = crate::settings::load(&dir);
    if s.tips_seen {
        return;
    }
    s.tips_seen = true;
    crate::settings::save(&dir, &s);
    show();
}
