//! An iPhone over Bluetooth, through BlueZ (docs/protocol.md §17): the small service an iPhone's AirBridge stays
//! subscribed to so this computer can wake it, and, on the same connection, reading the iPhone's own notifications and
//! calls (Apple Notification Center Service). Only bytes pass through here; their meaning is in `features::ancs`.

use std::collections::HashMap;
use tokio::sync::mpsc::{UnboundedReceiver, UnboundedSender};
use zbus::zvariant::{ObjectPath, OwnedObjectPath, OwnedValue, Value};
use zbus::{interface, Connection};

pub const SERVICE: &str = "a17b0017-6e0b-4b52-9c1e-5d2a61b0e001";
const HOST: &str = "a17b0017-6e0b-4b52-9c1e-5d2a61b0e002";
const PHONE: &str = "a17b0017-6e0b-4b52-9c1e-5d2a61b0e003";
const WAKE: &str = "a17b0017-6e0b-4b52-9c1e-5d2a61b0e004";

const APP: &str = "/com/airbridge/iphone";
const SVC: &str = "/com/airbridge/iphone/service0";
const ADVERT: &str = "/com/airbridge/iphone/advert0";
const AGENT: &str = "/com/airbridge/iphone/agent";

/// What came in. `device` is BlueZ's path for the iPhone.
#[derive(Debug)]
pub enum Event {
    /// The iPhone said who it is (its tag).
    Phone { device: String, tag: Vec<u8> },
    /// Its notifications can be read now.
    Reading { device: String },
    Source { device: String, data: Vec<u8> },
    Data { device: String, data: Vec<u8> },
    /// The iPhone refused the last write (that notification is gone).
    Refused { device: String },
    Gone { device: String },
}

pub enum Cmd {
    /// Something is waiting: every subscribed iPhone is signalled.
    Wake,
    /// Read this iPhone's notifications and calls (asks to pair the first time).
    Read { device: String },
    Write { device: String, data: Vec<u8> },
}

type Options = HashMap<String, OwnedValue>;
type Objects = HashMap<OwnedObjectPath, HashMap<String, HashMap<String, OwnedValue>>>;

struct Service;
#[interface(name = "org.bluez.GattService1")]
impl Service {
    #[zbus(property, name = "UUID")]
    fn uuid(&self) -> String {
        SERVICE.into()
    }
    #[zbus(property)]
    fn primary(&self) -> bool {
        true
    }
}

struct Char {
    uuid: &'static str,
    flag: &'static str,
    value: Vec<u8>,
    notifying: bool,
    events: UnboundedSender<Event>,
}
#[interface(name = "org.bluez.GattCharacteristic1")]
impl Char {
    #[zbus(property, name = "UUID")]
    fn uuid(&self) -> String {
        self.uuid.into()
    }
    #[zbus(property)]
    fn service(&self) -> ObjectPath<'static> {
        ObjectPath::from_static_str_unchecked(SVC)
    }
    #[zbus(property)]
    fn flags(&self) -> Vec<String> {
        vec![self.flag.into()]
    }
    #[zbus(property)]
    fn value(&self) -> Vec<u8> {
        self.value.clone()
    }
    #[zbus(property)]
    fn notifying(&self) -> bool {
        self.notifying
    }
    fn read_value(&self, _options: Options) -> Vec<u8> {
        self.value.clone()
    }
    fn write_value(&mut self, value: Vec<u8>, options: Options) {
        if let Some(device) = options.get("device").and_then(|v| <&ObjectPath>::try_from(v).ok()) {
            let _ = self.events.send(Event::Phone { device: device.to_string(), tag: value });
        }
    }
    fn start_notify(&mut self) {
        self.notifying = true;
    }
    fn stop_notify(&mut self) {
        self.notifying = false;
    }
}

struct Advert;
#[interface(name = "org.bluez.LEAdvertisement1")]
impl Advert {
    #[zbus(property, name = "Type")]
    fn kind(&self) -> String {
        "peripheral".into()
    }
    #[zbus(property, name = "ServiceUUIDs")]
    fn service_uuids(&self) -> Vec<String> {
        vec![SERVICE.into()]
    }
    fn release(&self) {}
}

/// Pairing with no code on this side: the iPhone's own "Pair?" question is the consent.
struct Agent;
#[interface(name = "org.bluez.Agent1")]
impl Agent {
    fn release(&self) {}
    fn request_confirmation(&self, _device: ObjectPath<'_>, _passkey: u32) {}
    fn request_authorization(&self, _device: ObjectPath<'_>) {}
    fn authorize_service(&self, _device: ObjectPath<'_>, _uuid: String) {}
    fn cancel(&self) {}
}

async fn proxy(c: &Connection, path: &str, iface: &str) -> zbus::Result<zbus::Proxy<'static>> {
    zbus::Proxy::new(c, "org.bluez", path.to_string(), iface.to_string()).await
}

async fn objects(c: &Connection) -> zbus::Result<Objects> {
    proxy(c, "/", "org.freedesktop.DBus.ObjectManager").await?.call("GetManagedObjects", &()).await
}

/// The characteristic `uuid` of `device`, once BlueZ has found it.
fn find_char(objs: &Objects, device: &str, uuid: &str) -> Option<String> {
    let prefix = format!("{device}/");
    objs.iter().find_map(|(p, i)| {
        let c = i.get("org.bluez.GattCharacteristic1")?;
        let u = c.get("UUID").and_then(|v| <&str>::try_from(v).ok())?;
        (p.as_str().starts_with(&prefix) && u.eq_ignore_ascii_case(uuid)).then(|| p.to_string())
    })
}

/// Offers the service and serves `cmds` until the sender is dropped. Err: this computer has no usable Bluetooth.
/// `ancs` = (notification source, control point, data source) UUIDs.
pub async fn run(tag: Vec<u8>, ancs: (&'static str, &'static str, &'static str), events: UnboundedSender<Event>, mut cmds: UnboundedReceiver<Cmd>) -> Result<(), String> {
    let e = |e: zbus::Error| e.to_string();
    let c = Connection::system().await.map_err(e)?;
    let objs = objects(&c).await.map_err(|_| "Bluetooth (BlueZ) isn't running".to_string())?;
    let adapter = objs
        .iter()
        .find(|(_, i)| i.contains_key("org.bluez.GattManager1") && i.contains_key("org.bluez.LEAdvertisingManager1"))
        .map(|(p, _)| p.to_string())
        .ok_or("This computer's Bluetooth can't be found by an iPhone")?;

    let ch = |uuid, flag, value| Char { uuid, flag, value, notifying: false, events: events.clone() };
    let o = c.object_server();
    o.at(APP, zbus::fdo::ObjectManager).await.map_err(e)?;
    o.at(SVC, Service).await.map_err(e)?;
    o.at(format!("{SVC}/char0"), ch(HOST, "read", tag)).await.map_err(e)?;
    o.at(format!("{SVC}/char1"), ch(PHONE, "write", vec![])).await.map_err(e)?;
    o.at(format!("{SVC}/char2"), ch(WAKE, "notify", vec![0])).await.map_err(e)?;
    o.at(ADVERT, Advert).await.map_err(e)?;
    o.at(AGENT, Agent).await.map_err(e)?;

    let none: HashMap<String, Value> = HashMap::new();
    let path = |p: &'static str| ObjectPath::from_static_str_unchecked(p);
    proxy(&c, &adapter, "org.bluez.GattManager1").await.map_err(e)?.call::<_, _, ()>("RegisterApplication", &(path(APP), &none)).await.map_err(e)?;
    proxy(&c, &adapter, "org.bluez.LEAdvertisingManager1").await.map_err(e)?.call::<_, _, ()>("RegisterAdvertisement", &(path(ADVERT), &none)).await.map_err(e)?;
    // Only for pairings this program starts; the desktop's own agent stays the default.
    let _ = proxy(&c, "/org/bluez", "org.bluez.AgentManager1").await.map_err(e)?.call::<_, _, ()>("RegisterAgent", &(path(AGENT), "NoInputNoOutput")).await;

    let mut count = 0u8;
    let mut points: HashMap<String, String> = HashMap::new();
    let (found_tx, mut found_rx) = tokio::sync::mpsc::unbounded_channel::<(String, Option<String>)>();
    loop {
        tokio::select! {
            f = found_rx.recv() => if let Some((device, point)) = f {
                match point {
                    Some(p) => { points.insert(device.clone(), p); let _ = events.send(Event::Reading { device }); }
                    None => { points.remove(&device); let _ = events.send(Event::Gone { device }); }
                }
            },
            m = cmds.recv() => match m {
                None => return Ok(()),
                Some(Cmd::Wake) => {
                    count = count.wrapping_add(1);
                    if let Ok(i) = o.interface::<_, Char>(format!("{SVC}/char2")).await {
                        let mut w = i.get_mut().await;
                        w.value = vec![count];
                        if w.notifying {
                            let _ = w.value_changed(i.signal_emitter()).await;
                        }
                    }
                }
                Some(Cmd::Read { device }) => {
                    if !points.contains_key(&device) {
                        tokio::spawn(read(c.clone(), device, ancs, events.clone(), found_tx.clone()));
                    }
                }
                Some(Cmd::Write { device, data }) => {
                    if let Some(p) = points.get(&device) {
                        let mut opt: HashMap<&str, Value> = HashMap::new();
                        opt.insert("type", "request".into());
                        let r: zbus::Result<()> = match proxy(&c, p, "org.bluez.GattCharacteristic1").await {
                            Ok(x) => x.call("WriteValue", &(data, opt)).await,
                            Err(e) => Err(e),
                        };
                        if r.is_err() {
                            let _ = events.send(Event::Refused { device });
                        }
                    }
                }
            }
        }
    }
}

/// Pairs if needed, finds the iPhone's notification service, subscribes, and passes on what it says until it goes.
async fn read(c: Connection, device: String, ancs: (&'static str, &'static str, &'static str), events: UnboundedSender<Event>, found: UnboundedSender<(String, Option<String>)>) {
    let r = async {
        let dev = proxy(&c, &device, "org.bluez.Device1").await?;
        if !dev.get_property::<bool>("Paired").await.unwrap_or(false) {
            dev.call::<_, _, ()>("Pair", &()).await?;
        }
        // iOS shows the service only to a paired device, and BlueZ takes a moment to list it.
        let mut chars = None;
        for _ in 0..30 {
            let objs = objects(&c).await?;
            if let (Some(a), Some(b), Some(d)) = (find_char(&objs, &device, ancs.0), find_char(&objs, &device, ancs.1), find_char(&objs, &device, ancs.2)) {
                chars = Some((a, b, d));
                break;
            }
            tokio::time::sleep(std::time::Duration::from_secs(1)).await;
        }
        let Some((source, control, data)) = chars else { return Err(zbus::Error::Failure("the iPhone doesn't offer its notifications".into())) };
        use futures_util::StreamExt;
        let mut changes = Vec::new();
        // Data first: an answer must never come before someone listens for it.
        for p in [&data, &source] {
            let props = zbus::fdo::PropertiesProxy::builder(&c).destination("org.bluez")?.path(p.clone())?.build().await?;
            changes.push(props.receive_properties_changed().await?);
        }
        proxy(&c, &data, "org.bluez.GattCharacteristic1").await?.call::<_, _, ()>("StartNotify", &()).await?;
        let _ = found.send((device.clone(), Some(control)));
        proxy(&c, &source, "org.bluez.GattCharacteristic1").await?.call::<_, _, ()>("StartNotify", &()).await?;
        let gone = zbus::fdo::PropertiesProxy::builder(&c).destination("org.bluez")?.path(device.clone())?.build().await?;
        let mut gone = gone.receive_properties_changed().await?;
        let (mut src, mut dat) = (changes.pop().unwrap(), changes.pop().unwrap());
        let bytes = |s: &zbus::fdo::PropertiesChanged| -> Option<Vec<u8>> {
            let a = s.args().ok()?;
            Vec::<u8>::try_from(a.changed_properties().get("Value")?.try_clone().ok()?).ok()
        };
        loop {
            tokio::select! {
                biased;
                s = dat.next() => match s { Some(s) => if let Some(d) = bytes(&s) { let _ = events.send(Event::Data { device: device.clone(), data: d }); }, None => break },
                s = src.next() => match s { Some(s) => if let Some(d) = bytes(&s) { let _ = events.send(Event::Source { device: device.clone(), data: d }); }, None => break },
                s = gone.next() => match s {
                    Some(s) => {
                        let off = s.args().ok().and_then(|a| a.changed_properties().get("Connected").and_then(|v| bool::try_from(v).ok())) == Some(false);
                        if off { break; }
                    }
                    None => break,
                },
            }
        }
        Ok::<(), zbus::Error>(())
    }
    .await;
    if let Err(e) = r {
        eprintln!("airbridge: iPhone notifications: {e}");
    }
    let _ = found.send((device, None));
}
