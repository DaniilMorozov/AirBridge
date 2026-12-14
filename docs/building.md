# Building AirBridge

Run these from the top of the repository.

| | |
|---|---|
| Android | `cd android && ./gradlew assembleDebug` (or open `android/` in Android Studio) |
| macOS | open `macOS/AirBridge.xcodeproj` in Xcode 26 and run |
| Windows | `dotnet build windows/AirBridge/AirBridge.csproj -r win-x64 -p:Platform=x64` (.NET 8 SDK) |
| Linux | `cd linux && cargo build --release` (Rust; see [linux/README.md](../linux/README.md) for the packages it needs) |
| iOS | open `iOS/AirBridge.xcodeproj` in Xcode 26 and run (see [iOS/README.md](../iOS/README.md)) |

Every app speaks the same documented protocol, [protocol.md](protocol.md). That's also where to start if you
want to write a client for something else.

## Sending a change

Pull requests are welcome. Commits start with the folder they touch: `android:`, `macOS:`, `windows:`, `linux:`, `iOS:` or
`repo:`.
