#!/usr/bin/env python3
"""Gives a one-file AirBridge.exe the plain manifest: no <msix> package-identity element.

Where Windows rejects that element, an exe carrying it doesn't start at all ("the application has failed to start
because its side-by-side configuration is incorrect"), so the download must never carry it. The installed copy gets
the identity manifest back only after Windows accepted it there (AirBridge/Install.cs, which writes the same text).
Rewritten in place at the same length, padded with spaces after the root element. Usage: plain_manifest.py AirBridge.exe
"""
import sys

PLAIN = ('<?xml version="1.0" encoding="utf-8"?><assembly manifestVersion="1.0" xmlns="urn:schemas-microsoft-com:asm.v1">'
         '<assemblyIdentity version="1.0.0.0" name="AirBridge.app"/>'
         '<trustInfo xmlns="urn:schemas-microsoft-com:asm.v2"><security><requestedPrivileges xmlns="urn:schemas-microsoft-com:asm.v3">'
         '<requestedExecutionLevel level="asInvoker" uiAccess="false"/></requestedPrivileges></security></trustInfo>'
         '<compatibility xmlns="urn:schemas-microsoft-com:compatibility.v1"><application>'
         '<supportedOS Id="{8e0f7a12-bfb3-4fe8-b9a5-48fd50a15a9a}"/></application></compatibility></assembly>').encode()

path = sys.argv[1]
data = bytearray(open(path, "rb").read())
if data.count(b"<assembly manifestVersion") != 1:
    sys.exit(f"{path}: expected exactly one manifest")
at = data.find(b"<assembly manifestVersion")
start = data.rfind(b"<?xml", 0, at)
end = data.find(b"</assembly>", at) + len(b"</assembly>")
if start < 0 or len(PLAIN) > end - start:
    sys.exit(f"{path}: manifest not found or too small")
data[start:end] = PLAIN + b" " * (end - start - len(PLAIN))
open(path, "wb").write(data)
assert b"msix.v1" not in data[start:end]
print(f"{path}: plain manifest ({len(PLAIN)} of {end - start} bytes)")
