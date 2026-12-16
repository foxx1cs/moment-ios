#!/usr/bin/env python3
"""Check the exact unsigned IPA users will sign with Sideloadly. Uses only Python's standard library."""
import argparse
import hashlib
import json
from pathlib import Path, PurePosixPath
import plistlib
import re
import struct
import sys
import zipfile

ROOT = Path(__file__).resolve().parents[1]
APP = "Payload/Moment.app/"
WIDGET = APP + "PlugIns/MomentWidgets.appex/"


def require(test, message):
    if not test:
        raise ValueError(message)


def config(key):
    source = (ROOT / "Config/Shared.xcconfig").read_text()
    match = re.search(r"^" + key + r" = (.+)$", source, re.MULTILINE)
    require(match, "Missing " + key)
    return match.group(1).strip()


def check_executable(ipa, path):
    require(ipa.getinfo(path).external_attr >> 16 & 0o111, f"Missing executable mode on {path}")
    binary = ipa.read(path)
    magic, cpu, _, kind, count, size = struct.unpack_from("<6I", binary)
    require((magic, cpu, kind) == (0xfeedfacf, 0x100000c, 2), f"Expected arm64 Mach-O executable at {path}")
    offset = 32
    device = False
    for _ in range(count):
        command, length = struct.unpack_from("<2I", binary, offset)
        require(length >= 8 and offset + length <= 32 + size <= len(binary), "Invalid Mach-O command")
        if command == 0x32:  # LC_BUILD_VERSION
            device = struct.unpack_from("<I", binary, offset + 8)[0] == 2  # PLATFORM_IOS
        require(command != 0x1d, "Unsigned release unexpectedly contains an LC_CODE_SIGNATURE")
        offset += length
    require(device and offset == 32 + size, f"Missing iOS device build information for {path}")


def check_bundle(ipa, base, identifier, previous):
    info = plistlib.loads(ipa.read(base + "Info.plist"))
    expected = {
        "CFBundleIdentifier": identifier,
        "CFBundleShortVersionString": config("MARKETING_VERSION"),
        "CFBundleVersion": config("CURRENT_PROJECT_VERSION"),
        "MinimumOSVersion": config("IPHONEOS_DEPLOYMENT_TARGET"),
        "CFBundlePackageType": "APPL" if base == APP else "XPC!",
        "DTPlatformName": "iphoneos",
    }
    for key, value in expected.items():
        require(info[key] == value, f"{base}{key}: expected {value}, got {info[key]}")
    if previous:
        with zipfile.ZipFile(previous) as old:
            prior = plistlib.loads(old.read(base + "Info.plist"))
        for key in ["CFBundleIdentifier", "AppGroupIdentifier", "MinimumOSVersion"]:
            require(info[key] == prior[key], f"{base}{key} changed from previous release")
        require(int(info["CFBundleVersion"]) > int(prior["CFBundleVersion"]), "Build number did not increase")
    check_executable(ipa, base + info["CFBundleExecutable"])
    actions = json.loads(ipa.read(base + "Metadata.appintents/extract.actionsdata"))
    expected_intents = ({"NextMomentIntent", "CreateMomentIntent", "MomentCatalogIntent"} if base == APP
                        else {"CountdownConfiguration"})
    require(expected_intents.issubset(actions["actions"]), f"Missing App Intents in {base}")
    if base == APP:
        require(len(actions["autoShortcuts"]) >= 3, "Missing Siri phrases")
    strings = plistlib.loads(ipa.read(base + "en.lproj/Localizable.strings"))
    for key in ["С момента", "Орбита", "Горизонт", "Стиль виджета"]:
        require(strings.get(key), f"Missing English translation for {key} in {base}")
    print(f"PASS {identifier} {info['CFBundleShortVersionString']} ({info['CFBundleVersion']}) "
          f"{info['DTSDKName']}, arm64 device, iOS {info['MinimumOSVersion']}+, App Intents and English strings")
    return info


def validate(path, bundle, previous=None):
    with zipfile.ZipFile(path) as ipa:
        require(ipa.testzip() is None, "Damaged IPA")
        names = ipa.namelist()
        require(len(names) == len(set(names)), "Duplicate paths in archive")
        for name in names:
            require(name.startswith("Payload/") and ".." not in PurePosixPath(name).parts, f"Invalid path {name}")
            require(not name.endswith("embedded.mobileprovision") and "/_CodeSignature/" not in name,
                    "Unexpected provisioning profile or signature")
        app = check_bundle(ipa, APP, bundle, previous)
        widget = check_bundle(ipa, WIDGET, bundle + ".widgets", previous)
        require(app["AppGroupIdentifier"] == widget["AppGroupIdentifier"] == "group." + bundle,
                "Invalid shared group identifier")
        require(widget["NSExtension"]["NSExtensionPointIdentifier"] == "com.apple.widgetkit-extension",
                "Missing WidgetKit extension")
        require(app["NSSupportsLiveActivities"] is True, "Live Activities disabled")
        require("moment" in app["CFBundleURLTypes"][0]["CFBundleURLSchemes"], "Missing URL scheme")
        orientations = app["UISupportedInterfaceOrientations"]
        require(all("UIInterfaceOrientation" + mode in orientations
                    for mode in ["Portrait", "LandscapeLeft", "LandscapeRight"]), "Missing iPhone orientations")
        icons = app["CFBundleIcons"]
        require(icons["CFBundlePrimaryIcon"]["CFBundleIconName"] == "AppIcon", "Missing default app icon")
        require(set(icons["CFBundleAlternateIcons"]) == {"Midnight", "Dusk", "Aurora"},
                "Incorrect alternate app icons")
        require(ipa.getinfo(APP + "Assets.car").file_size > 0, "Empty assets")
        privacy = plistlib.loads(ipa.read(APP + "PrivacyInfo.xcprivacy"))
        require(privacy["NSPrivacyTracking"] is False and not privacy["NSPrivacyCollectedDataTypes"],
                "Unexpected tracking declaration")
        for language in ["ru", "en"]:
            permissions = plistlib.loads(ipa.read(APP + language + ".lproj/InfoPlist.strings"))
            for key in ["NSFaceIDUsageDescription", "NSCalendarsFullAccessUsageDescription"]:
                require(app.get(key) and permissions.get(key), f"Missing {key} ({language})")
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    print("PASS ZIP, permissions, unsigned executables, extension, icons, landscape, privacy and deep links")
    print(f"{path.name}  {path.stat().st_size} bytes  SHA-256 {digest}")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--bundle", default="com.example.moment")
    parser.add_argument("--previous", type=Path, help="Older IPA for update compatibility checks")
    args = parser.parse_args()
    try:
        validate(args.archive, args.bundle, args.previous)
    except Exception as error:
        print(f"FAIL {error}", file=sys.stderr)
        sys.exit(1)
