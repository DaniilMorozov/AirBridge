# What works where

Each system allows different things, so not every feature is on every device.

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
