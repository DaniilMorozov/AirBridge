//! The question GNOME's Files (`org.gnome.NautilusPreviewer`) and Nemo (`org.nemo.Preview`) ask when Space is pressed on a file.

use std::sync::Arc;

type Show = Arc<dyn Fn(String, bool) + Send + Sync>;
type Close = Arc<dyn Fn() + Send + Sync>;

/// `ShowFile(uri, window, close if already shown)`: the newer interface.
struct Newer {
    show: Show,
    close: Close,
}

#[zbus::interface(name = "org.gnome.NautilusPreviewer2")]
impl Newer {
    async fn show_file(&self, uri: String, _window: String, close_if_shown: bool) {
        (self.show)(uri, close_if_shown);
    }
    async fn close(&self) {
        (self.close)();
    }
    #[zbus(property)]
    async fn visible(&self) -> bool {
        false
    }
    #[zbus(property)]
    async fn parent_handle(&self) -> String {
        String::new()
    }
}

/// `ShowFile(uri, xid, close if already shown)`: older Files.
struct Older {
    show: Show,
    close: Close,
}

#[zbus::interface(name = "org.gnome.NautilusPreviewer")]
impl Older {
    async fn show_file(&self, uri: String, _xid: i32, close_if_shown: bool) {
        (self.show)(uri, close_if_shown);
    }
    async fn close(&self) {
        (self.close)();
    }
}

/// `ShowFile(uri, xid, close if already shown)`: Nemo.
struct Nemo {
    show: Show,
    close: Close,
}

#[zbus::interface(name = "org.nemo.Preview")]
impl Nemo {
    async fn show_file(&self, uri: String, _xid: i32, close_if_shown: bool) {
        (self.show)(uri, close_if_shown);
    }
    async fn close(&self) {
        (self.close)();
    }
}

/// Answers until what it returns is dropped. Fails when something else already does.
pub async fn answer(show: impl Fn(String, bool) + Send + Sync + 'static, close: impl Fn() + Send + Sync + 'static) -> zbus::Result<zbus::Connection> {
    let (show, close): (Show, Close) = (Arc::new(show), Arc::new(close));
    zbus::connection::Builder::session()?
        .serve_at("/org/gnome/NautilusPreviewer", Newer { show: show.clone(), close: close.clone() })?
        .serve_at("/org/gnome/NautilusPreviewer", Older { show: show.clone(), close: close.clone() })?
        .serve_at("/org/nemo/Preview", Nemo { show, close })?
        .name("org.gnome.NautilusPreviewer")?
        .name("org.nemo.Preview")?
        .build()
        .await
}
