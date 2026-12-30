#!/usr/bin/env python3
"""Idempotently patches generated AndroidManifest.xml and iOS Info.plist."""
from __future__ import annotations

import plistlib
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ANDROID_NS = "http://schemas.android.com/apk/res/android"
ET.register_namespace("android", ANDROID_NS)

ANDROID_PERMISSIONS = [
    ("android.permission.INTERNET", {}),
    ("android.permission.RECORD_AUDIO", {}),
    ("android.permission.MODIFY_AUDIO_SETTINGS", {}),
    ("android.permission.BLUETOOTH", {"maxSdkVersion": "30"}),
    ("android.permission.BLUETOOTH_CONNECT", {}),
    ("android.permission.POST_NOTIFICATIONS", {}),
    ("android.permission.WAKE_LOCK", {}),
    ("android.permission.FOREGROUND_SERVICE", {}),
    ("android.permission.FOREGROUND_SERVICE_MICROPHONE", {}),
]

SERVICE_NAME = "com.pravera.flutter_foreground_task.service.ForegroundService"


def android_attr(name: str) -> str:
    return f"{{{ANDROID_NS}}}{name}"


def patch_android_manifest(manifest_path: Path) -> None:
    tree = ET.parse(manifest_path)
    root = tree.getroot()

    existing_perms = {
        elem.attrib.get(android_attr("name"))
        for elem in root.findall("uses-permission")
    }

    insert_idx = 0
    for perm_name, extra in ANDROID_PERMISSIONS:
        if perm_name in existing_perms:
            continue
        el = ET.Element("uses-permission")
        el.set(android_attr("name"), perm_name)
        for k, v in extra.items():
            el.set(android_attr(k), v)
        root.insert(insert_idx, el)
        insert_idx += 1

    app = root.find("application")
    if app is None:
        raise RuntimeError(f"No <application> tag found in {manifest_path}")

    app.set(android_attr("label"), "Rider Intercom")

    existing_services = {
        elem.attrib.get(android_attr("name"))
        for elem in app.findall("service")
    }
    if SERVICE_NAME not in existing_services:
        svc = ET.SubElement(app, "service")
        svc.set(android_attr("name"), SERVICE_NAME)
        svc.set(android_attr("foregroundServiceType"), "microphone")
        svc.set(android_attr("stopWithTask"), "true")
        svc.set(android_attr("exported"), "false")

    ET.indent(tree, space="    ")
    tree.write(manifest_path, encoding="utf-8", xml_declaration=True)
    print(f"[OK] Patched {manifest_path}")


def patch_ios_info_plist(plist_path: Path) -> None:
    with plist_path.open("rb") as f:
        data = plistlib.load(f)

    data["CFBundleDisplayName"] = "Rider Intercom"
    data["NSMicrophoneUsageDescription"] = (
        "Microphone access is required for helmet intercom voice chat."
    )
    data["NSBluetoothAlwaysUsageDescription"] = (
        "Bluetooth access routes intercom audio to your helmet headset."
    )
    data["NSBluetoothPeripheralUsageDescription"] = (
        "Bluetooth access routes intercom audio to your helmet headset."
    )

    modes = list(data.get("UIBackgroundModes", []))
    for mode in ("audio", "voip"):
        if mode not in modes:
            modes.append(mode)
    data["UIBackgroundModes"] = modes

    with plist_path.open("wb") as f:
        plistlib.dump(data, f, sort_keys=False)
    print(f"[OK] Patched {plist_path}")


def main() -> int:
    app_dir = Path(sys.argv[1] if len(sys.argv) > 1 else "app")
    manifest = app_dir / "android" / "app" / "src" / "main" / "AndroidManifest.xml"
    info_plist = app_dir / "ios" / "Runner" / "Info.plist"

    patched = 0
    if manifest.exists():
        patch_android_manifest(manifest)
        patched += 1
    if info_plist.exists():
        patch_ios_info_plist(info_plist)
        patched += 1

    if patched == 0:
        print(f"No AndroidManifest.xml or Info.plist found under {app_dir}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
