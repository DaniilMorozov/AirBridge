//! Look inside a file with Space, as on Windows and the Mac. GNOME's Files and Nemo ask another program for this
//! when Space is pressed (`org.gnome.NautilusPreviewer`, `org.nemo.Preview`; many systems have none). AirBridge
//! answers there when nothing else does: pictures, PDF, video and text, anything else by its name, size and date. Dolphin
//! and Thunar have no such question to answer.

use crate::ui::PreviewWindow;
use slint::ComponentHandle;
use std::cell::RefCell;
use std::path::{Path, PathBuf};
use std::sync::atomic::{AtomicBool, Ordering};

static OURS: AtomicBool = AtomicBool::new(false);

/// GNOME's own previewer is installed: that one keeps answering.
fn other_installed() -> bool {
    let dirs = std::env::var("XDG_DATA_DIRS").unwrap_or_else(|_| "/usr/local/share:/usr/share".into());
    dirs.split(':').any(|d| ["org.gnome.NautilusPreviewer", "org.nemo.Preview"].iter().any(|n| Path::new(d).join(format!("dbus-1/services/{n}.service")).exists()))
}

/// Whether a file manager here asks for previews and nobody else answers (the setting shows only then).
pub fn possible() -> bool {
    let has = |exe: &str| std::env::var("PATH").unwrap_or_default().split(':').any(|d| Path::new(d).join(exe).exists());
    (has("nautilus") || has("nemo")) && !other_installed()
}

pub fn on() -> bool {
    OURS.load(Ordering::Relaxed)
}

/// `file:///home/a/My%20file.png` as a path.
fn path_of(uri: &str) -> Option<PathBuf> {
    let rest = uri.strip_prefix("file://")?;
    let rest = &rest[rest.find('/')?..];
    let b = rest.as_bytes();
    let mut out = Vec::with_capacity(b.len());
    let mut i = 0;
    while i < b.len() {
        match (b[i], b.get(i + 1..i + 3).and_then(|h| std::str::from_utf8(h).ok()).and_then(|h| u8::from_str_radix(h, 16).ok())) {
            (b'%', Some(v)) => {
                out.push(v);
                i += 3;
            }
            (c, _) => {
                out.push(c);
                i += 1;
            }
        }
    }
    Some(std::os::unix::ffi::OsStringExt::from_vec(out)).map(|s: std::ffi::OsString| s.into())
}

#[derive(Debug, Clone, PartialEq)]
enum Inside {
    Picture { w: u32, h: u32, rgba: Vec<u8> },
    Svg(Vec<u8>),
    Words(String),
    Other,
}

const PICTURE_MAX: u32 = 2400;

fn picture(bytes: &[u8]) -> Option<Inside> {
    let img = image::load_from_memory(bytes).ok()?;
    let img = if img.width() > PICTURE_MAX || img.height() > PICTURE_MAX { img.thumbnail(PICTURE_MAX, PICTURE_MAX) } else { img };
    let rgba = img.to_rgba8();
    Some(Inside::Picture { w: rgba.width(), h: rgba.height(), rgba: rgba.into_raw() })
}

/// The first page or frame, by a tool most desktops have; its picture comes over stdout or a file in our own folder.
fn by_tool(path: &Path) -> Option<Inside> {
    let dir = std::env::temp_dir().join(format!("airbridge-look-{}", std::process::id()));
    std::fs::create_dir_all(&dir).ok()?;
    let out = dir.join("page.png");
    let _ = std::fs::remove_file(&out);
    let ext = ext_of(path);
    let run = |cmd: &str, args: &[&std::ffi::OsStr]| std::process::Command::new(cmd).args(args).stdout(std::process::Stdio::null()).stderr(std::process::Stdio::null()).status().is_ok_and(|s| s.success());
    let o = std::ffi::OsStr::new;
    if ext == "pdf" {
        // pdftoppm adds the ending itself.
        run("pdftoppm", &[o("-png"), o("-singlefile"), o("-scale-to"), o("1600"), path.as_os_str(), dir.join("page").as_os_str()]);
    } else {
        let _ = run("ffmpegthumbnailer", &[o("-s"), o("1280"), o("-i"), path.as_os_str(), o("-o"), out.as_os_str()])
            || run("ffmpeg", &[o("-v"), o("quiet"), o("-y"), o("-ss"), o("1"), o("-i"), path.as_os_str(), o("-frames:v"), o("1"), out.as_os_str()]);
    }
    let r = std::fs::read(&out).ok().and_then(|b| picture(&b));
    let _ = std::fs::remove_dir_all(&dir);
    r
}

fn ext_of(path: &Path) -> String {
    path.extension().map(|e| e.to_string_lossy().to_lowercase()).unwrap_or_default()
}

fn look(path: &Path) -> Inside {
    use std::io::Read;
    let size = std::fs::metadata(path).map_or(0, |m| m.len());
    let read = |max: u64| -> Option<Vec<u8>> {
        let mut b = Vec::new();
        std::fs::File::open(path).ok()?.take(max).read_to_end(&mut b).ok()?;
        Some(b)
    };
    let found = match ext_of(path).as_str() {
        "png" | "jpg" | "jpeg" | "webp" | "gif" | "bmp" if size < 200 << 20 => read(size).and_then(|b| picture(&b)),
        "svg" if size < 8 << 20 => read(size).map(Inside::Svg),
        "pdf" | "mp4" | "mkv" | "webm" | "mov" | "avi" | "m4v" | "heic" | "avif" => by_tool(path),
        _ => None,
    };
    if let Some(f) = found {
        return f;
    }
    // Text, whatever it is called: the first part of it has no zero bytes and reads as UTF-8 (a letter cut at the end is fine).
    match read(128 * 1024) {
        Some(b) if !b.is_empty() && !b.contains(&0) => match std::str::from_utf8(&b) {
            Ok(t) => Inside::Words(t.into()),
            Err(e) if e.valid_up_to() + 4 >= b.len() => Inside::Words(String::from_utf8_lossy(&b[..e.valid_up_to()]).into()),
            Err(_) => Inside::Other,
        },
        _ => Inside::Other,
    }
}

thread_local! {
    static WINDOW: RefCell<Option<PreviewWindow>> = const { RefCell::new(None) };
    static SHOWN: RefCell<Option<PathBuf>> = const { RefCell::new(None) };
}

fn detail(path: &Path, inside: &Inside) -> String {
    let m = std::fs::metadata(path).ok();
    let mut d = vec![m.as_ref().filter(|m| m.is_file()).map_or(crate::tr!("Folder"), |m| crate::ui::size_text(m.len()))];
    if let Inside::Picture { w, h, .. } = inside {
        if matches!(ext_of(path).as_str(), "png" | "jpg" | "jpeg" | "webp" | "gif" | "bmp") && *w < PICTURE_MAX && *h < PICTURE_MAX {
            d.push(format!("{w} × {h}"));
        }
    }
    if let Some(t) = m.and_then(|m| m.modified().ok()) {
        d.push(chrono::DateTime::<chrono::Local>::from(t).format("%d.%m.%Y %H:%M").to_string());
    }
    d.join(" · ")
}

/// Shows the file (worked out off the UI thread), or closes the window when it is this one's second Space.
fn show(path: PathBuf, close_if_shown: bool) {
    let name = path.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default();
    std::thread::spawn(move || {
        let inside = look(&path);
        let about = detail(&path, &inside);
        let _ = slint::invoke_from_event_loop(move || {
            let visible = WINDOW.with(|w| w.borrow().as_ref().is_some_and(|w| w.window().is_visible()));
            if visible && close_if_shown && SHOWN.with(|s| s.borrow().as_deref() == Some(path.as_path())) {
                hide();
                return;
            }
            if WINDOW.with(|w| w.borrow().is_none()) {
                let Ok(w) = PreviewWindow::new() else { return };
                crate::words!(w);
                w.on_done(hide);
                w.on_open(|| {
                    if let Some(p) = SHOWN.with(|s| s.borrow().clone()) {
                        let _ = std::process::Command::new("xdg-open").arg(p).spawn();
                    }
                    hide();
                });
                w.on_step(|by| {
                    if let Some(p) = SHOWN.with(|s| s.borrow().clone()).and_then(|p| next_to(&p, by)) {
                        show(p, false);
                    }
                });
                WINDOW.with(|x| *x.borrow_mut() = Some(w));
            }
            WINDOW.with(|x| {
                let x = x.borrow();
                let Some(w) = x.as_ref() else { return };
                w.set_name(name.as_str().into());
                w.set_detail(about.as_str().into());
                let mut size = (520.0f32, 360.0f32);
                match inside {
                    Inside::Picture { w: pw, h: ph, rgba } => {
                        size = (pw as f32, ph as f32);
                        w.set_picture(slint::Image::from_rgba8(slint::SharedPixelBuffer::clone_from_slice(&rgba, pw, ph)));
                        w.set_kind("picture".into());
                    }
                    Inside::Svg(b) => {
                        size = (640.0, 480.0);
                        w.set_picture(slint::Image::load_from_svg_data(&b).unwrap_or_default());
                        w.set_kind("picture".into());
                    }
                    Inside::Words(t) => {
                        size = (760.0, 520.0);
                        w.set_words(t.as_str().into());
                        w.set_kind("text".into());
                    }
                    Inside::Other => w.set_kind("file".into()),
                }
                SHOWN.with(|s| *s.borrow_mut() = Some(path.clone()));
                if !w.window().is_maximized() {
                    // As large as what is in it, up to most of the screen.
                    let sf = w.window().scale_factor();
                    let (sw, sh) = platform::window::screen_size().map_or((1280.0, 720.0), |(a, b)| (a as f32 / sf, b as f32 / sf));
                    let k = (sw * 0.7 / size.0).min(sh * 0.7 / size.1).min(1.0);
                    let (ww, wh) = ((size.0 * k).max(420.0), (size.1 * k).max(240.0) + 56.0);
                    w.window().set_size(slint::LogicalSize::new(ww, wh));
                    w.window().set_position(slint::LogicalPosition::new((sw - ww) / 2.0, (sh - wh) / 2.5));
                }
                let _ = w.show();
                platform::window::activate_own(&name);
                w.invoke_focus_keys();
            });
        });
    });
}

fn hide() {
    WINDOW.with(|w| {
        if let Some(w) = w.borrow().as_ref() {
            let _ = w.hide();
        }
    });
}

/// The file before or after it in its folder, by name.
fn next_to(path: &Path, by: i32) -> Option<PathBuf> {
    let mut all: Vec<PathBuf> = std::fs::read_dir(path.parent()?).ok()?.flatten().map(|e| e.path()).filter(|p| p.is_file() && !p.file_name().is_some_and(|n| n.to_string_lossy().starts_with('.'))).collect();
    all.sort_by_key(|p| p.file_name().map(|n| n.to_string_lossy().to_lowercase()));
    let i = all.iter().position(|p| p == path)? as i32 + by;
    all.get(usize::try_from(i).ok()?).cloned()
}

/// Answers the file managers while the setting is on. Runs for as long as the app does.
pub async fn serve() {
    loop {
        let want = possible() && crate::settings::load(&net::store::default_dir()).preview_space;
        if want && !on() {
            match platform::previewer::answer(
                |uri, close| {
                    if let Some(p) = path_of(&uri) {
                        show(p, close);
                    }
                },
                || {
                    let _ = slint::invoke_from_event_loop(hide);
                },
            )
            .await
            {
                Ok(held) => {
                    OURS.store(true, Ordering::Relaxed);
                    while possible() && crate::settings::load(&net::store::default_dir()).preview_space {
                        tokio::time::sleep(std::time::Duration::from_secs(2)).await;
                    }
                    drop(held);
                    OURS.store(false, Ordering::Relaxed);
                }
                Err(e) => eprintln!("airbridge: preview with Space: {e}"),
            }
        }
        tokio::time::sleep(std::time::Duration::from_secs(5)).await;
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn uris_are_paths() {
        assert_eq!(path_of("file:///home/a/My%20file.png").unwrap(), PathBuf::from("/home/a/My file.png"));
        assert_eq!(path_of("file://host/tmp/%C3%A9").unwrap(), PathBuf::from("/tmp/é"));
        assert_eq!(path_of("trash:///x"), None);
    }

    #[test]
    fn it_knows_what_is_inside() {
        let d = tempfile::tempdir().unwrap();
        let f = |n: &str, b: &[u8]| {
            let p = d.path().join(n);
            std::fs::write(&p, b).unwrap();
            p
        };
        assert_eq!(look(&f("a.conf", b"one = 1\n")), Inside::Words("one = 1\n".into()));
        assert_eq!(look(&f("b.bin", &[0, 1, 2, 0])), Inside::Other);
        assert!(matches!(look(&f("i.png", include_bytes!("../assets/icon-32.png"))), Inside::Picture { w: 32, h: 32, .. }));
        assert_eq!(next_to(&d.path().join("a.conf"), 1).unwrap(), d.path().join("b.bin"));
        assert_eq!(next_to(&d.path().join("a.conf"), -1), None);
    }
}
