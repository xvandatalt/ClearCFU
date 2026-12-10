# ClearCFU

A lightweight **TrollStore** utility for non-jailbroken iOS 14.0 – 17.0 devices to inspect and clear stubborn **Settings Suggestions** (*CoreFollowUp* items) such as:

- **Verify iPhone Passcode** (*Xác nhận mật mã của iPhone*)
- **iCloud Storage Almost Full** (*Dung lượng iCloud gần đầy*)
- **Software Update Available** (*Có bản cập nhật phần mềm*) & stuck red **(1)** Settings badge

## How It Works

1. **CoreFollowUp XPC (`com.apple.private.followup`):** Dynamically loads `/System/Library/PrivateFrameworks/CoreFollowUp.framework/CoreFollowUp` and uses `FLTopLevelViewModel` / `FLFollowUpController` to list and clear pending items natively.
2. **SQLite Fallback (`items.db`):** If a stubborn item refuses XPC dismissal, ClearCFU can back up `/var/mobile/Library/CoreFollowUp/items.db` to `items.db.bak` and clear rows directly via `libsqlite3`.
3. **Software Update Badge Cleaner:** Clears `kBadgedForSoftwareUpdateKey` and `kBadgedForSoftwareUpdateJumpOnceKey` in `/var/mobile/Library/Preferences/com.apple.Preferences.plist`.
4. **RootHelper (`com.apple.private.persona-mgmt`):** Minimal embedded helper that restarts `followupd`, `cfprefsd`, `Preferences`, or `SpringBoard` using native `sysctl` + `kill` (no external `killall` binary required).

> **Note (Non-Jailbroken Limitation):** Without tweak injection, Apple daemons (`cloudd`, `cdpd`, `softwareupdateservicesd`) may re-create certain suggestions after a reboot or iCloud sync. For OTA updates, pair ClearCFU with a tvOS Beta Profile and delete any downloaded update in *Settings → General → iPhone Storage*.

## Building `.tipa`

### GitHub Actions (Recommended)
Every push to `main` (or manual **Actions → Build ClearCFU TIPA → Run workflow**) builds and `ldid`-signs `ClearCFU.tipa` on `macos-15-intel` and uploads it as a downloadable workflow artifact.

### Local macOS Build
```bash
brew install xcodegen ldid
xcodegen generate
xcodebuild -project ClearCFU.xcodeproj -scheme RootHelper -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO
xcodebuild -project ClearCFU.xcodeproj -scheme ClearCFU -configuration Release -sdk iphoneos CODE_SIGNING_ALLOWED=NO
```

## Localization
- Primary: **English** (`en`)
- Secondary: **Vietnamese** (`vi`)
