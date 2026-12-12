# AirBridge for iPhone and iPad

The iOS app joins your Mac, Windows PC, Linux computer and Android phone over your own Wi-Fi, end to end encrypted, with
the same protocol as the other apps ([docs/protocol.md](../docs/protocol.md)).

## What it does

- **Clipboard both ways.** What your computer copies is on the iPhone's clipboard. What you copy on the iPhone goes out
  when you open AirBridge, or with a double-tap on the back of the iPhone (a ready-made Send Clipboard shortcut, set up
  from the app), the Action Button, Control Center or Siri.
- **Files and photos both ways.** Send from the app or from any share sheet (AirBridge sends straight from the sheet).
  Received files are in the Files app under On My iPhone › AirBridge.
- **Notifications and calls** from your Android phone and your computers, with reply, buttons and dismiss, and Android
  calls you can answer or decline. Mute an app or hide one notification on the iPhone only.
- **Battery levels** of your other devices, and the iPhone's own on them.

## What iOS doesn't allow

iOS suspends apps soon after they leave the screen and never lets an app read the clipboard in the background, read other
apps' notifications, or see who is calling. So AirBridge connects while it is open, sends the clipboard when you open it
or double-tap, and can't put the iPhone's own notifications or calls on your computers. Windows and Linux can read those
over Bluetooth the way a smartwatch does; iOS doesn't offer that to Macs.

## Build

Open `AirBridge.xcodeproj` in Xcode 26 or newer and run the `AirBridge` scheme (iOS 18 or newer). The share sheet is the
`AirBridgeShare` extension; `Shared/` holds the network code both use, copied from the Mac app with the host role removed.
With a free Apple account the app has to be reinstalled every 7 days.
