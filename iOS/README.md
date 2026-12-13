# AirBridge for iPhone and iPad

The iOS app joins your Mac, Windows PC, Linux computer and Android phone over your own Wi-Fi, end to end encrypted, with
the same protocol as the other apps ([docs/protocol.md](../docs/protocol.md)).

## What it does

- **Clipboard both ways.** What your computer copies is on the iPhone's clipboard. What you copy on the iPhone goes out
  when you open AirBridge, or with a double-tap on the back, Control Center, the Lock Screen, the Action Button, a widget or Siri.
- **AirBridge keyboard.** A strip you switch to for a moment: the last texts your other devices copied, one tap from any
  text field, and a Send button.
- **Trackpad and keyboard** for a Mac, PC, Linux computer or Android phone, with slides, media and, if you like, the volume buttons.
- **Any device's screen**, live, with touch: tap, drag, scroll, right-click, zoom.
- **This screen on a computer**, through iOS's screen broadcast (view only).
- **Files and photos both ways**, from the app or any share sheet. Big ones keep going after you leave (iOS 26). Received
  files are in the Files app under On My iPhone › AirBridge, and in Photos if you switch that on.
- **Notifications and calls** from your Android phone and your computers, with reply, buttons and dismiss.
- **AirWeb.** A QR code that lets anyone on the same Wi-Fi swap files with the iPhone from a browser, while AirBridge is open.
- **Batteries and screen time** of your other devices, and Face ID to unlock an Android phone.
- **In the background**, if you switch it on: computers signal over Bluetooth and AirBridge wakes for a few seconds
  ([protocol §17](../docs/protocol.md)).

## What iOS doesn't allow

An app can't read the clipboard in the background, notice a copy, read other apps' notifications, see who is calling, read
Screen Time, or let another device touch the screen. Linux and Windows read the iPhone's notifications and calls over
Bluetooth instead, the way a smartwatch does; macOS hides that from apps.

## Build

Open `AirBridge.xcodeproj` in Xcode 26 or newer and run the `AirBridge` scheme (iOS 18 or newer). `Shared/` holds the network code, copied from the Mac app with the host role removed; `Common/` what the widgets need
too; `Share/`, `Keyboard/`, `Broadcast/` and `Widgets/` are the extensions (`ExtensionStubs/` stands in for the app in two of them).
With a free Apple account the app has to be reinstalled every 7 days.
