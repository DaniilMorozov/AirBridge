//! The iPhone service against a stand-in for BlueZ on a private bus: what it registers, the iPhone saying who it is,
//! waking it, pairing, and its notification service read and written. Skipped where there is no dbus-daemon.
#![cfg(target_os = "linux")]

use platform::iphone::{run, Cmd, Event};
use std::collections::HashMap;
use std::io::{BufRead, BufReader};
use std::process::{Command, Stdio};
use std::time::Duration;
use tokio::sync::mpsc::{unbounded_channel, UnboundedReceiver, UnboundedSender};
use zbus::zvariant::{ObjectPath, OwnedObjectPath, OwnedValue, Value};
use zbus::{interface, message::Header, Connection};

const DEV: &str = "/org/bluez/hci0/dev_AA_BB";
const A: &str = "00000000-0000-0000-0000-0000000000a1";
const B: &str = "00000000-0000-0000-0000-0000000000b2";
const C: &str = "00000000-0000-0000-0000-0000000000c3";

struct Adapter(UnboundedSender<(String, String)>);
#[interface(name = "org.bluez.GattManager1")]
impl Adapter {
    fn register_application(&self, #[zbus(header)] h: Header<'_>, app: ObjectPath<'_>, _o: HashMap<String, OwnedValue>) {
        let _ = self.0.send((h.sender().unwrap().to_string(), app.to_string()));
    }
}
struct Ads;
#[interface(name = "org.bluez.LEAdvertisingManager1")]
impl Ads {
    fn register_advertisement(&self, _a: ObjectPath<'_>, _o: HashMap<String, OwnedValue>) {}
}
struct Agents;
#[interface(name = "org.bluez.AgentManager1")]
impl Agents {
    fn register_agent(&self, _a: ObjectPath<'_>, _c: String) {}
}
struct Device {
    paired: bool,
}
#[interface(name = "org.bluez.Device1")]
impl Device {
    fn pair(&mut self) {
        self.paired = true;
    }
    #[zbus(property)]
    fn paired(&self) -> bool {
        self.paired
    }
    #[zbus(property)]
    fn connected(&self) -> bool {
        true
    }
}
struct Remote {
    uuid: &'static str,
    value: Vec<u8>,
    log: UnboundedSender<(&'static str, Vec<u8>)>,
}
#[interface(name = "org.bluez.GattCharacteristic1")]
impl Remote {
    #[zbus(property, name = "UUID")]
    fn uuid(&self) -> String {
        self.uuid.to_uppercase()
    }
    #[zbus(property)]
    fn value(&self) -> Vec<u8> {
        self.value.clone()
    }
    fn start_notify(&self) {
        let _ = self.log.send((self.uuid, vec![]));
    }
    fn write_value(&self, v: Vec<u8>, _o: HashMap<String, OwnedValue>) -> zbus::fdo::Result<()> {
        if v == [9] {
            return Err(zbus::fdo::Error::Failed("gone".into()));
        }
        let _ = self.log.send((self.uuid, v));
        Ok(())
    }
}

async fn next<T>(rx: &mut UnboundedReceiver<T>, what: &str) -> T {
    tokio::time::timeout(Duration::from_secs(8), rx.recv()).await.unwrap_or_else(|_| panic!("nothing came: {what}")).unwrap()
}

#[tokio::test(flavor = "multi_thread")]
async fn an_iphone_is_woken_and_read() {
    let Ok(mut bus) = Command::new("dbus-daemon").args(["--session", "--nofork", "--print-address"]).stdout(Stdio::piped()).spawn() else { return };
    let mut addr = String::new();
    BufReader::new(bus.stdout.take().unwrap()).read_line(&mut addr).unwrap();
    std::env::set_var("DBUS_SYSTEM_BUS_ADDRESS", addr.trim());

    let bluez = Connection::system().await.unwrap();
    let (reg_tx, mut reg) = unbounded_channel();
    let (log_tx, mut log) = unbounded_channel();
    let o = bluez.object_server();
    o.at("/", zbus::fdo::ObjectManager).await.unwrap();
    o.at("/org/bluez/hci0", Adapter(reg_tx)).await.unwrap();
    o.at("/org/bluez/hci0", Ads).await.unwrap();
    o.at("/org/bluez", Agents).await.unwrap();
    o.at(DEV, Device { paired: false }).await.unwrap();
    for (i, uuid) in [A, B, C].into_iter().enumerate() {
        o.at(format!("{DEV}/service1/char{i}"), Remote { uuid, value: vec![], log: log_tx.clone() }).await.unwrap();
    }
    bluez.request_name("org.bluez").await.unwrap();

    let (ev_tx, mut ev) = unbounded_channel();
    let (cmd, cmd_rx) = unbounded_channel();
    let app = tokio::spawn(run(vec![7; 16], (A, B, C), ev_tx, cmd_rx));

    // BlueZ asks the program for its service right after it registers.
    let (who, path) = next(&mut reg, "the registration").await;
    let om = zbus::Proxy::new(&bluez, who.clone(), path.clone(), "org.freedesktop.DBus.ObjectManager").await.unwrap();
    let objs: HashMap<OwnedObjectPath, HashMap<String, HashMap<String, OwnedValue>>> = om.call("GetManagedObjects", &()).await.unwrap();
    let chars: Vec<_> = objs.iter().filter(|(_, i)| i.contains_key("org.bluez.GattCharacteristic1")).collect();
    assert_eq!(chars.len(), 3);
    assert!(objs.values().any(|i| i.contains_key("org.bluez.GattService1")));
    let ch = |n: u8| {
        let (b, w, p) = (bluez.clone(), who.clone(), format!("{path}/service0/char{n}"));
        async move { zbus::Proxy::new(&b, w, p, "org.bluez.GattCharacteristic1").await.unwrap() }
    };
    let none: HashMap<&str, Value> = HashMap::new();
    let tag: Vec<u8> = ch(0).await.call("ReadValue", &(&none,)).await.unwrap();
    assert_eq!(tag, vec![7; 16]);

    // The iPhone says who it is.
    let mut opt: HashMap<&str, Value> = HashMap::new();
    opt.insert("device", ObjectPath::try_from(DEV).unwrap().into());
    let _: () = ch(1).await.call("WriteValue", &(vec![1u8, 2], opt)).await.unwrap();
    assert!(matches!(next(&mut ev, "its tag").await, Event::Phone { device, tag } if device == DEV && tag == [1, 2]));

    // It subscribes, and is woken.
    let wake = ch(2).await;
    let _: () = wake.call("StartNotify", &()).await.unwrap();
    use futures_util::StreamExt;
    let props = zbus::fdo::PropertiesProxy::builder(&bluez).destination(who.clone()).unwrap().path(format!("{path}/service0/char2")).unwrap().build().await.unwrap();
    let mut changes = props.receive_properties_changed().await.unwrap();
    cmd.send(Cmd::Wake).unwrap_or_else(|_| panic!());
    let s = tokio::time::timeout(Duration::from_secs(5), changes.next()).await.expect("the wake signal").unwrap();
    assert!(s.args().unwrap().changed_properties().contains_key("Value"));

    // Its notifications: paired first, both subscribed, then data, writes and a refusal.
    cmd.send(Cmd::Read { device: DEV.into() }).unwrap_or_else(|_| panic!());
    assert_eq!(next(&mut log, "answers subscribed first").await.0, C);
    assert!(matches!(next(&mut ev, "reading").await, Event::Reading { .. }));
    assert_eq!(next(&mut log, "then the list").await.0, A);
    assert!(o.interface::<_, Device>(DEV).await.unwrap().get().await.paired);
    tokio::time::sleep(Duration::from_millis(200)).await;
    let src = o.interface::<_, Remote>(format!("{DEV}/service1/char0")).await.unwrap();
    for n in 0..3u8 {
        let mut r = src.get_mut().await;
        r.value = vec![0, 0, 4, 1, n, 0, 0, 0];
        r.value_changed(src.signal_emitter()).await.unwrap();
    }
    for n in 0..3u8 {
        assert!(matches!(next(&mut ev, "a notification").await, Event::Source { data, .. } if data[4] == n), "none is lost in a burst");
    }
    cmd.send(Cmd::Write { device: DEV.into(), data: vec![2, 5] }).unwrap_or_else(|_| panic!());
    assert_eq!(next(&mut log, "the write").await, (B, vec![2, 5]));
    cmd.send(Cmd::Write { device: DEV.into(), data: vec![9] }).unwrap_or_else(|_| panic!());
    assert!(matches!(next(&mut ev, "the refusal").await, Event::Refused { .. }));
    drop(cmd);
    assert!(app.await.unwrap().is_ok());
    let _ = bus.kill();
}
