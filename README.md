# AirBridge

[![Latest release](https://img.shields.io/github/v/release/ShazanZaidii/AirBridge?label=release&color=333)](https://github.com/ShazanZaidii/AirBridge/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/ShazanZaidii/AirBridge/total?color=333)](https://github.com/ShazanZaidii/AirBridge/releases)
[![License: AGPL-3.0](https://img.shields.io/badge/license-AGPL--3.0-333)](LICENSE.md)
[![Platforms](https://img.shields.io/badge/Android%20%C2%B7%20iPhone%20%C2%B7%20macOS%20%C2%B7%20Windows%20%C2%B7%20Linux-333)](#download)

Copy on your phone, paste on your laptop. Push your mouse off the edge of the Mac and keep going on the Windows PC. Answer
your Android's calls from Linux. AirBridge does what Apple's devices do for each other, for the devices you actually own.

It runs on your own Wi-Fi. No account, no cloud, no server, nothing collected.

[![Android](https://img.shields.io/badge/Android-APK-1f1f1f?style=for-the-badge&logo=android&logoColor=white)](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-Android.apk)
[![Windows](https://img.shields.io/badge/Windows-x64%20.exe-1f1f1f?style=for-the-badge&logo=data%3Aimage%2Fsvg%2Bxml%3Bbase64%2CPHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAyNCAyNCI%2BPHBhdGggZmlsbD0id2hpdGUiIGQ9Ik0xIDFoMTAuNXYxMC41SDF6TTEyLjUgMUgyM3YxMC41SDEyLjV6TTEgMTIuNWgxMC41VjIzSDF6TTEyLjUgMTIuNUgyM1YyM0gxMi41eiIvPjwvc3ZnPg%3D%3D)](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-Windows-x64.exe)
[![macOS](https://img.shields.io/badge/macOS-dmg-1f1f1f?style=for-the-badge&logo=apple&logoColor=white)](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-macOS.dmg)
[![Linux](https://img.shields.io/badge/Linux-AppImage-1f1f1f?style=for-the-badge&logo=linux&logoColor=white)](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-Linux-x86_64.AppImage)
[![iPhone](https://img.shields.io/badge/iPhone-ipa-1f1f1f?style=for-the-badge&logo=ios&logoColor=white)](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-iOS-unsigned.ipa)

One click, always the latest version. ARM PCs and Linux on ARM, and what to do the first time you open it: [all downloads](#download).

[Website](https://shazanzaidi.com/airbridge/) · [Download](#download) · [What it does](#what-it-does) · [Protocol](docs/protocol.md) · [Report a bug](https://github.com/ShazanZaidii/AirBridge/issues)

## Download

| | Get it | Needs | The first time |
|---|---|---|---|
| **Android** | [AirBridge-Android.apk](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-Android.apk) | Android 8.0 or newer | Allow installs from your browser or Files app if asked, then Install |
| **Windows** | [AirBridge-Windows-x64.exe](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-Windows-x64.exe) · [ARM64 (Snapdragon)](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-Windows-ARM64.exe) | Windows 10 (2004) or 11 | Double-click. If Windows warns, More info › Run anyway. It installs itself, no admin needed |
| **macOS** | [AirBridge-macOS.dmg](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-macOS.dmg) | Apple silicon, macOS 26.1 or newer | Drag to Applications. If it won't open: System Settings › Privacy & Security › Open Anyway |
| **Linux** | [x86_64 AppImage](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-Linux-x86_64.AppImage) · [ARM64 AppImage](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-Linux-aarch64.AppImage) | X11 or Wayland (GNOME, KDE, Sway, Hyprland…) | Allow it to run as a program (or `chmod +x`), then open it. It adds itself to your app menu |
| **iPhone, iPad** | [AirBridge-iOS-unsigned.ipa](https://github.com/ShazanZaidii/AirBridge/releases/latest/download/AirBridge-iOS-unsigned.ipa) | iOS 18 or newer | Install with AltStore or Sideloadly. An App Store version comes later |

Windows uninstalls from Settings › Apps › Installed apps. Older versions and checksums are on
[Releases](https://github.com/ShazanZaidii/AirBridge/releases).

Put two devices on the same Wi-Fi, open AirBridge on both, and pick the other one from the list. Scan the QR code or
check that both screens show the same digits. That's the only setup. Each app then walks you through the permissions it
needs, one at a time.

## What it does

**Clipboard.** Copy text, a picture or a few files on one device and paste on another. Between computers it just happens.
The Android phone sends what you copy by itself too, once you switch on Typing & Clipboard in its settings. The floating
bubble and a quick settings tile are there for an app that copies without showing it. Screenshots taken on the phone are ready
to paste on your computers too, once you pick their folder in Settings.

**Files.** Send anything, any size, to any paired device. Or drag files off the edge of your screen and drop them on the
next one. About 60–87 MB/s between a Mac and a phone on Wi-Fi 6, encrypted ([numbers](#how-fast-it-is)).

**One keyboard and mouse.** Arrange your screens once, then move the pointer across the edge onto another computer or
your Android phone, like Universal Control. It goes on from there to the next device, all the way round and back to where it
started; two devices can share an edge. On the phone it scrolls, flicks and swipes like a finger, and the keyboard works with
it: Home, Back, open apps, volume, brightness, music, from a Mac's keys or a PC's. Your phone can also be a trackpad and
keyboard for any computer, and several devices work together: point on the phone, type on the PC, both on your Mac.

**Calls and notifications.** Your phone's notifications show on your computers: reply, clear, press their buttons. Calls
ring on the computer you're using (only one of them), and you can answer, decline or end them there. On Linux you
can also talk through the computer's mic and speakers. A Mac and a Linux computer share their own notifications with your
other devices too.

**Screen mirroring.** Your phone's screen in a window on your computer, controlled with the mouse and keyboard. Any
computer's screen on your phone or on another computer. Pro mirroring (one-time setup over wireless debugging) is
smoother and doesn't need the phone to ask every time.

**Unlock with Touch ID.** Move the cursor onto your locked Android phone, touch the Mac's fingerprint sensor, and the
phone opens, app locks included. You teach the phone your pattern or PIN once; it's kept encrypted on the phone and never
leaves it. Only in the APK from here, not in a Play Store build.

**iPhone and iPad.** Send the clipboard with a double-tap on the back, from Control Center, the Lock Screen, a widget or the
AirBridge keyboard, which also puts what your computer copied into any app. Send and receive files and photos from any
share sheet. Use the iPhone as a trackpad, keyboard and slide clicker, see and control any computer's screen on it, or show
its own screen on a computer. Your computers can wake AirBridge over Bluetooth when something is waiting, and Linux and
Windows can show the iPhone's own notifications and calls, with Answer and Decline. Much of this is new in 3.4 and hasn't
been on a real iPhone yet (marked ⁶ and ⁷ below): please [say how it goes](https://github.com/ShazanZaidii/AirBridge/issues).

**Screen time and batteries.** Your Android phone's battery shows in macOS's own Batteries widget and in the menu bar's
battery list, next to your Mac and headphones, and so do your Windows and Linux computers. Screen time from the phone and
the computers adds up on one page, in a Mac widget, and on the Linux desktop.

**Look inside a file.** Select a file in Explorer on Windows, or in GNOME Files or Nemo on Linux, and press Space, as on a Mac.

**Your language.** English, German, French, Hindi, Bengali, Tamil, Telugu, Marathi, Gujarati and Kannada, picked in AirBridge's
Settings on every device.

**Updates.** A new version says so in a small card in the app. One click installs it (Android, Windows, Mac and Linux).

**AirWeb.** Show a QR code and anyone on the same Wi-Fi can swap files with you from a browser. Nothing to install on
their side.

### Which device does what

| | Android | iPhone ⁵ | macOS | Windows | Linux |
|---|:-:|:-:|:-:|:-:|:-:|
| Send and receive files | ✓ | ✓ | ✓ | ✓ | ✓ |
| Drag files onto another screen | | | ✓ | ✓ | ✓ ¹ |
| Shared clipboard (text, pictures, files) | ✓ | ✓ | ✓ | ✓ | ✓ |
| Lead the keyboard and mouse onto other screens | | | ✓ | ✓ | ✓ |
| Be controlled by another device | ✓ | | ✓ | ✓ | ✓ |
| Phone as a trackpad and keyboard | ✓ | ✓ ⁶ | | | |
| Show your Android phone's notifications and calls | | ✓ | ✓ | ✓ | ✓ |
| Talk on the computer during a call | | | ² | ⁴ | ✓ ³ |
| Its own notifications on your other devices | ✓ | | ✓ | ⁴ | ✓ |
| Mirror an Android phone and control it, Pro mirroring | | | ✓ | ✓ | ✓ |
| See and control a computer's screen | ✓ | ✓ ⁶ | ✓ | ✓ | ✓ |
| Share its screen with other devices | ✓ | ✓ ⁶ | ✓ | ✓ | ✓ |
| Show an iPhone's own notifications and calls | | | (✓) ⁸ | ✓ ⁷ | ✓ ⁷ |
| Unlock an Android phone with Touch ID or Face ID | | ✓ ⁶ | ✓ | | |
| Its screen time on every device | ✓ | | ✓ | ✓ | ✓ |
| Battery widgets for all your devices | | ✓ ⁶ | ✓ | ⁴ | ✓ |
| AirWeb (files with any browser) | ✓ | ✓ ⁶ | ✓ | ✓ | ✓ |

¹ On Wayland a drag can't follow the pointer onto another screen (Wayland doesn't let apps see a drag outside their own windows); you drop on AirBridge's dock instead.

² macOS doesn't let apps carry a phone call's Bluetooth audio, so on a Mac the call's audio stays on the phone.

³ New in 3.3 and not yet tried on real Bluetooth hardware: tell us how it goes.

⁴ Windows lets only signed, packaged apps read the PC's notifications, carry call audio and show widgets. The one-file download can't do that yet: it needs a code-signing certificate. Everything else works.

⁵ iOS pauses apps you leave. Switch on "Reach this iPhone when AirBridge is closed" and your computers can wake it over Bluetooth for a few seconds when something is waiting (Mac, Windows and Linux). New in 3.4, not yet tried on a real iPhone.

⁶ New in 3.4, not yet tried on a real iPhone. An iPhone's screen is view only, through iOS's own screen broadcast. AirWeb works while AirBridge is open.

⁷ Over Bluetooth, like a smartwatch; the call's sound stays on the iPhone. New in 3.4, not yet tried with a real iPhone.

⁸ Part of macOS, not of AirBridge. With your own iPhone, macOS already does this itself: calls ring on the Mac, and notifications come through iPhone Mirroring where Apple offers it. Other apps aren't allowed to.

## Privacy and security

- No server, no account, nothing collected. Your data goes from one of your devices to another over your network and nowhere else.
- When it starts, AirBridge looks on GitHub whether there is a new version. Nothing about you or your device is in that request,
  and a switch in Settings turns it off.
- Devices pair once (QR code, or matching digits on both screens). After that everything is encrypted: an ECDH key
  exchange, then AES-256-GCM. The details are in [docs/protocol.md](docs/protocol.md).
- The Android remote-control services switch themselves off while Google Pay, PhonePe, Paytm or BHIM is open (Android asks
  once to allow that: Usage access).
- There hasn't been an outside security audit yet. The code and the protocol are open so anyone can check.

## How fast it is

Files between a MacBook Pro (M1 Pro) and a vivo V2404 on the phone's 5 GHz hotspot (Wi-Fi 6, 1200 Mbps link), 300 MB to
1 GB files, MB/s:

| | Mac → Android | Android → Mac |
|---|---|---|
| AirBridge | 60–87 | 73–78 |
| The Wi-Fi link itself (raw TCP, nothing saved) | 72–87 | 75–76 |
| LocalSend ¹ | ~12 | ~23 |

AirBridge moves files about as fast as the Wi-Fi carries them, encrypted. ¹ From LocalSend issue
[#384](https://github.com/localsend/localsend/issues/384) (a similar setup, not the same devices).

## Build it yourself

| | |
|---|---|
| Android | `cd android && ./gradlew assembleDebug` (or open `android/` in Android Studio) |
| macOS | open `macOS/AirBridge.xcodeproj` in Xcode 26 and run |
| Windows | `dotnet build windows/AirBridge/AirBridge.csproj -r win-x64 -p:Platform=x64` (.NET 8 SDK) |
| Linux | `cd linux && cargo build --release` (Rust; see [linux/README.md](linux/README.md) for the packages it needs) |
| iOS | open `iOS/AirBridge.xcodeproj` in Xcode 26 and run (see [iOS/README.md](iOS/README.md)) |

Every app speaks the same documented protocol, [docs/protocol.md](docs/protocol.md). That's also where to start if you
want to write a client for something else.

## Questions

**Do I need internet?** No, only to get new versions. Devices talk to each other directly on the same network. Some guest and public Wi-Fi blocks
that; a phone hotspot works around it.

**Does the phone have to be unlocked or open?** No. AirBridge runs in the background. Android asks for a few permissions
(notification access, accessibility for remote control) and the app explains each one before it asks.

**Is it like KDE Connect, LocalSend or Phone Link?** Same spirit. LocalSend sends files and text. KDE Connect does much of
this too and is at its best on Linux. Phone Link does calls, notifications and the phone's screen, but only on Windows.
AirBridge does those across Android, iPhone, Mac, Windows and Linux, and adds one mouse and keyboard across screens,
dragging files from one screen to the next, and Touch ID unlock.

**What about iPhone?** There's an iPhone app: clipboard, files and photos, your other devices' notifications and calls, and,
new in 3.4, a trackpad and keyboard, your computers' screens, widgets and AirWeb. iOS pauses apps you leave and doesn't let
another device control the iPhone through an app, so it does less than the Android app. It's sideloaded for now; an App
Store version comes later.

**Is it free?** Yes, and it stays open: it's licensed under the [GNU AGPL v3](LICENSE.md).

AirBridge is an independent project, not affiliated with Apple. Apple names are only used to describe what a feature is
like.

## Contributing

Bug reports and ideas are welcome in [Issues](https://github.com/ShazanZaidii/AirBridge/issues), and pull requests too.
Commits start with the folder they touch (`android:`, `macOS:`, `windows:`, `linux:`, `iOS:`, `repo:`).

## A note from me

(writing this at 2am on August 14th)

AirBridge is a cross platform tool that allows you to:
- Discover AirBridge devices nearby (should be on same network, Supported Devices - Android, MacOS, Windows)
- Once connected, have shared clipboard,
- Send media in one click like AirDrop,
- Control your mac from Android or Android from Mac 


Also, NO DATA IS COLLECTED. The source code is completely opensource and you are free to inspect. There is literally no server/ DB connected. 


The Windows version is here now, in the `windows/` folder. It sat on my drive in a different city for a while, which is why it took so long. The build will show up in the releases tab once I publish it :) 

Also yes, the Linux app is in development now. But i cant promise about the iOS support as the app needs several "Trust me bro" permissions.. haha, such as - Accessibility to control device remotely, Clipboard access to actually share clipboard data, Draw over other apps and all. But yeah i will give it a shot.

The android and macOS release can be found in the releases tab.

And if you are asking for a tutorial, please try to discover the app yourself. 😤 (I will attach once i have the windows and linux release with me..) 
