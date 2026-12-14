//! The app in the user's language. English is the key; the other languages are in assets/words.json, made from i18n/*.json,
//! the same lists for every system (tools/i18n/build.py). What has no translation yet stays English.

use std::collections::HashMap;
use std::sync::RwLock;

/// Code and own name, in the order the list shows them; "" = as the system is set.
pub const CHOICES: [(&str, &str); 12] = [
    ("", ""),
    ("en", "English"),
    ("hi", "हिन्दी"),
    ("bn", "বাংলা"),
    ("ta", "தமிழ்"),
    ("te", "తెలుగు"),
    ("mr", "मराठी"),
    ("gu", "ગુજરાતી"),
    ("kn", "ಕನ್ನಡ"),
    ("de", "Deutsch"),
    ("fr", "Français"),
    ("es", "Español"),
];

static LIST: RwLock<Option<HashMap<String, String>>> = RwLock::new(None);

/// The language of the desktop, from the usual variables.
fn system() -> String {
    ["LC_ALL", "LC_MESSAGES", "LANG"].iter().find_map(|k| std::env::var(k).ok().filter(|v| !v.is_empty())).map(|v| v.chars().take(2).collect()).unwrap_or_default()
}

fn load(code: &str) -> HashMap<String, String> {
    let code = if code.is_empty() { system() } else { code.to_string() };
    let mut all: HashMap<String, HashMap<String, String>> = serde_json::from_str(include_str!("../assets/words.json")).unwrap_or_default();
    all.remove(&code).unwrap_or_default()
}

/// Uses this language from now on ("" = the desktop's).
pub fn choose(code: &str) {
    *LIST.write().unwrap() = Some(load(code));
}

/// The text in the user's language, its {0}, {1}… left in.
pub fn find(english: &str) -> String {
    if LIST.read().unwrap().is_none() {
        choose(if cfg!(test) { "en" } else { "" });
    }
    let list = LIST.read().unwrap();
    let Some(d) = list.as_ref().filter(|d| !d.is_empty()) else { return english.into() };
    // One translation for "this PC" and "this Mac", for "Send Files…" and "Send files".
    const ENDS: [char; 3] = ['.', '…', '।'];
    let same = ["PC", "Mac", "iPhone"].iter().fold(english.to_string(), |s, a| s.replace(&format!("his {a}"), "his computer"));
    let Some(t) = d.get(&same.trim_end_matches(ENDS).trim().to_lowercase()) else { return english.into() };
    let bare = t.trim_end_matches(ENDS);
    if english.ends_with('…') {
        format!("{bare}…")
    } else if english.ends_with('.') {
        if t.len() > bare.len() && !t.ends_with('…') { t.clone() } else { format!("{bare}.") }
    } else {
        bare.into()
    }
}

/// [`find`] with {0}, {1}… filled in: `tr!("Send {0} to {1}", file, device)`.
pub fn fill(english: &str, with: &[String]) -> String {
    with.iter().enumerate().fold(find(english), |s, (i, v)| s.replace(&format!("{{{i}}}"), v))
}

#[macro_export]
macro_rules! tr {
    ($s:expr $(, $a:expr)* $(,)?) => { $crate::words::fill($s, &[$(format!("{}", $a)),*]) };
}

thread_local! {
    /// Redraws the open windows after the language changed. UI thread.
    static REDRAW: std::cell::RefCell<Vec<Box<dyn Fn()>>> = const { std::cell::RefCell::new(Vec::new()) };
}

pub fn on_change(f: impl Fn() + 'static) {
    REDRAW.with(|r| r.borrow_mut().push(Box::new(f)));
}

pub fn changed() {
    REDRAW.with(|r| r.borrow().iter().for_each(|f| f()));
}

/// Gives a window its texts, and new ones when the language changes.
#[macro_export]
macro_rules! words {
    ($win:expr) => {{
        use slint::ComponentHandle;
        let w = $win.as_weak();
        $win.global::<$crate::ui::W>().on_lookup(|s, _| $crate::words::find(&s).into());
        $win.global::<$crate::ui::W>().on_lookup1(|s, a, _| $crate::words::fill(&s, &[a.to_string()]).into());
        $crate::words::on_change(move || {
            if let Some(w) = w.upgrade() {
                let g = w.global::<$crate::ui::W>();
                g.set_rev(g.get_rev() + 1);
            }
        });
    }};
}

#[cfg(test)]
mod tests {
    #[test]
    fn spelling_does_not_matter() {
        super::choose("de");
        let f = super::find;
        assert_eq!((f("Send files"), f("Send Files…"), f("Send files…")), ("Dateien senden".into(), "Dateien senden…".into(), "Dateien senden…".into()));
        assert_eq!(f("This computer's screen time"), "Bildschirmzeit dieses PCs");
        assert_eq!((f("Nothing here"), f("no such text")), ("Nichts hier".into(), "no such text".into()));
        super::choose("es");
        assert_eq!((f("This PC's keys, working the {0} way."), f("Esc three times leaves it.")), ("Las teclas de esta PC, con funcionamiento de {0}.".into(), "Esc tres veces para salir.".into()));
        super::choose("en");
        assert_eq!(f("Send files"), "Send files");
    }

    #[test]
    fn every_language_has_its_list_and_the_placeholders_stay() {
        let all: std::collections::HashMap<String, std::collections::HashMap<String, String>> = serde_json::from_str(include_str!("../assets/words.json")).unwrap();
        for (code, _) in super::CHOICES.iter().skip(2) {
            let d = all.get(*code).unwrap_or_else(|| panic!("no list for {code}"));
            for (en, t) in d {
                for i in 0..5 {
                    let p = format!("{{{i}}}");
                    assert_eq!(en.contains(&p), t.contains(&p), "{code}: {en} -> {t}");
                }
            }
        }
    }
}
