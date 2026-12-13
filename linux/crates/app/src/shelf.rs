//! The drop shelf: a small target that comes out in the corner while files are being dragged anywhere, like on Windows.
//! One device that takes files gets them at once; with several the shelf asks which.

use crate::ui::{ShelfTarget, ShelfWindow};
use slint::{ComponentHandle, ModelRc, VecModel};
use std::cell::{Cell, RefCell};
use std::path::PathBuf;
use std::rc::Rc;
use std::time::Duration;

type Targets = Rc<dyn Fn() -> Vec<ShelfTarget>>;
type Send = Rc<dyn Fn(&str, Vec<PathBuf>)>;

struct Shelf {
    win: ShelfWindow,
    targets: Targets,
    send: Send,
    files: RefCell<Vec<PathBuf>>,
    /// Its files arrive one event each.
    gathering: Cell<bool>,
}

thread_local! {
    static SHELF: RefCell<Option<Rc<Shelf>>> = const { RefCell::new(None) };
}

/// `targets`: the devices that take files now; `send`: to one of them. UI thread, once.
pub fn setup(targets: impl Fn() -> Vec<ShelfTarget> + 'static, send: impl Fn(&str, Vec<PathBuf>) + 'static) {
    let Ok(win) = ShelfWindow::new() else { return };
    crate::words!(win);
    let s = Rc::new(Shelf { win, targets: Rc::new(targets), send: Rc::new(send), files: Default::default(), gathering: Cell::new(false) });
    let me = Rc::downgrade(&s);
    s.win.on_picked(move |id| {
        if let Some(s) = me.upgrade() {
            (s.send)(&id, std::mem::take(&mut s.files.borrow_mut()));
            let _ = s.win.hide();
        }
    });
    let me = Rc::downgrade(&s);
    s.win.on_closed(move || {
        if let Some(s) = me.upgrade() {
            s.files.borrow_mut().clear();
            let _ = s.win.hide();
        }
    });
    use slint::winit_030::{winit::event::WindowEvent, EventResult, WinitWindowAccessor};
    let me = Rc::downgrade(&s);
    s.win.window().on_winit_window_event(move |_, ev| {
        let Some(s) = me.upgrade() else { return EventResult::Propagate };
        match ev {
            WindowEvent::HoveredFile(_) => s.win.set_hover(true),
            WindowEvent::HoveredFileCancelled => s.win.set_hover(false),
            WindowEvent::DroppedFile(path) => {
                if !s.gathering.replace(true) {
                    s.files.borrow_mut().clear();
                    let me = Rc::downgrade(&s);
                    slint::Timer::single_shot(Duration::from_millis(150), move || {
                        if let Some(s) = me.upgrade() {
                            s.gathering.set(false);
                            s.dropped();
                        }
                    });
                }
                s.files.borrow_mut().push(path.clone());
            }
            _ => {}
        }
        EventResult::Propagate
    });
    SHELF.with(|x| *x.borrow_mut() = Some(s));
}

impl Shelf {
    fn dropped(&self) {
        self.win.set_hover(false);
        let to = (self.targets)();
        match to.len() {
            0 => {
                self.files.borrow_mut().clear();
                let _ = self.win.hide();
            }
            1 => self.win.invoke_picked(to[0].id.clone()),
            _ => {
                let files = self.files.borrow();
                let what = match files.as_slice() {
                    [one] => one.file_name().map(|n| n.to_string_lossy().into_owned()).unwrap_or_default(),
                    many => crate::tr!("{0} files", many.len()),
                };
                self.win.set_heading(crate::tr!("Choose where to send {0}", what).into());
                self.win.set_targets(ModelRc::new(VecModel::from(to)));
                self.place();
            }
        }
    }

    /// The lower right corner, over a dock or panel.
    fn place(&self) {
        let Some((sw, sh)) = platform::window::screen_size() else { return };
        let sf = self.win.window().scale_factor();
        let rows = (self.targets)().len() as f32;
        let h = if slint::Model::row_count(&self.win.get_targets()) > 0 { 54.0 + rows * 40.0 } else { 92.0 };
        self.win.window().set_position(slint::PhysicalPosition::new(sw - ((264.0 + 24.0) * sf) as i32, sh - ((h + 72.0) * sf) as i32));
    }
}

/// A drag of files began (true) or ended (false). UI thread.
pub fn drag(started: bool) {
    let Some(s) = SHELF.with(|x| x.borrow().clone()) else { return };
    if started {
        if (s.targets)().is_empty() || slint::Model::row_count(&s.win.get_targets()) > 0 && s.win.window().is_visible() {
            return;
        }
        s.win.set_targets(ModelRc::default());
        s.win.set_hover(false);
        let to = (s.targets)();
        s.win.set_heading(if to.len() == 1 { crate::tr!("Drop to send to {0}", to[0].name) } else { crate::tr!("Drop to send") }.into());
        s.place();
        let _ = s.win.show();
        s.place();
        slint::Timer::single_shot(Duration::from_millis(80), || {
            platform::window::skip_taskbar("AirBridge drop shelf");
        });
    } else {
        // The drop itself may still be on its way.
        slint::Timer::single_shot(Duration::from_millis(500), move || {
            if !s.gathering.get() && slint::Model::row_count(&s.win.get_targets()) == 0 {
                let _ = s.win.hide();
            }
        });
    }
}
