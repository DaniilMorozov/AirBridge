//! The app in the user's language. English is the key; the other languages are in assets/words.json, made from i18n/*.json,
//! the same lists for every system (tools/i18n/build.py). What has no translation yet stays English.

use std::collections::HashMap;
use std::sync::RwLock;

/// Code and own name, in the order the list shows them; "" = as the system is set.
pub const CHOICES: [(&str, &str); 11] = [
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
    if let Some(t) = d.get(english) {
        return t.clone();
    }
    // One translation for "this PC", "this Mac", "this computer", and with or without the dots of a menu.
    let same = ["PC", "Mac", "iPhone"].iter().fold(english.to_string(), |s, a| s.replace(&format!("his {a}"), "his computer"));
    if let Some(t) = d.get(&same) {
        return t.clone();
    }
    for end in ['…', '.'] {
        if let Some(base) = same.strip_suffix(end) {
            if let Some(t) = d.get(base) {
                return format!("{t}{end}");
            }
        } else if let Some(t) = d.get(&format!("{same}{end}")) {
            return t.trim_end_matches([end, '।']).to_string();
        }
    }
    english.into()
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
