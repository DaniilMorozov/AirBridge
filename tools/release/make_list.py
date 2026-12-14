#!/usr/bin/env python3
"""Writes updates.json, the list the apps look at for a new version (docs/releasing.md).
   make_list.py <version> <folder with the downloads> <what's new, a sentence or two>"""
import hashlib, json, os, sys

BASE = "https://github.com/ShazanZaidii/AirBridge/releases/download/v{}/"
FILES = {
    "android": "AirBridge-Android.apk", "macos": "AirBridge-macOS.dmg",
    "windows-x64": "AirBridge-Windows-x64.exe", "windows-arm64": "AirBridge-Windows-ARM64.exe",
    "linux-x86_64": "AirBridge-Linux-x86_64.AppImage", "linux-aarch64": "AirBridge-Linux-aarch64.AppImage",
}
version, folder, notes = sys.argv[1:4]
files = {}
for system, name in FILES.items():
    data = open(os.path.join(folder, name), "rb").read()
    files[system] = {"url": BASE.format(version) + name, "size": len(data), "sha256": hashlib.sha256(data).hexdigest()}
with open(os.path.join(folder, "updates.json"), "w") as f:
    json.dump({"v": 1, "version": version, "notes": notes.strip(), "files": files}, f, indent=1, ensure_ascii=False)
