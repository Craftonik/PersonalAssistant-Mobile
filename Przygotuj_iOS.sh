#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
[[ "$(uname -s)" == Darwin ]] || { echo "Potrzebny macOS (np. GitHub Actions)."; exit 1; }
command -v flutter >/dev/null
if [[ ! -f ios/Runner.xcodeproj/project.pbxproj ]]; then
  scaffold="$(mktemp -d)"
  trap 'rm -rf "$scaffold"' EXIT
  flutter create --no-pub --platforms=ios --org pl.personalassistant --project-name personal_assistant "$scaffold/assistant"
  cp -R "$scaffold/assistant/ios" .
fi
# Current stable Flutter uses UIScene/implicit engine callbacks.
grep -q UIScene ios/Runner/Info.plist || { echo "Użyj aktualnego Flutter (3.41+ z UIScene)."; exit 1; }
cp native/ios/AppDelegate.swift ios/Runner/AppDelegate.swift
python3 - <<'PY'
from pathlib import Path
import plistlib
p=Path("ios/Runner/Info.plist")
with p.open("rb") as f: data=plistlib.load(f)
data.update({
    "CFBundleDisplayName":"Personal Assistant",
    "NSFaceIDUsageDescription":"Odblokowanie prywatnego asystenta.",
    "NSCameraUsageDescription":"Zdjęcia, dokumenty i paragony.",
    "NSPhotoLibraryUsageDescription":"Import zdjęcia lub dokumentu.",
    "NSPhotoLibraryAddUsageDescription":"Zapis dokumentów wybranych przez użytkownika.",
    "ITSAppUsesNonExemptEncryption":True,
})
with p.open("wb") as f: plistlib.dump(data,f)
# iPhone supported target; use 15+ for Vision language introspection and modern lifecycle.
p=Path("ios/Runner.xcodeproj/project.pbxproj")
import re
s=p.read_text()
s=re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [\d.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 15.0;', s)
# Keychain plugin uses the default app access group; no shared app group or paid entitlement.
ent=Path("ios/Runner/Runner.entitlements")
with ent.open("wb") as f: plistlib.dump({"keychain-access-groups":[]},f)
if "CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;" not in s:
    s=re.sub(r'(?m)^([ \t]*)(PRODUCT_BUNDLE_IDENTIFIER = pl\.personalassistant\.personalAssistant;)',r'\1CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;\n\1\2',s)
p.write_text(s)
pod=Path("ios/Podfile")
if pod.exists():
    s=pod.read_text()
    s=re.sub(r"(?m)^#?\s*platform :ios, ['\"][^'\"]+['\"]", "platform :ios, '15.0'",s)
    pod.write_text(s)
PY
# Use the project icon instead of the default Flutter branding.
icon_dir="ios/Runner/Assets.xcassets/AppIcon.appiconset"
if [[ -d "$icon_dir" ]]; then
  sips -z 1024 1024 pwa/assets/icon-512.png --out "$icon_dir/PersonalAssistant.png" >/dev/null
  python3 -c 'import json,sys; json.dump({"images":[{"filename":"PersonalAssistant.png","idiom":"universal","platform":"ios","size":"1024x1024"}],"info":{"author":"xcode","version":1}},open(sys.argv[1],"w"))' "$icon_dir/Contents.json"
fi
flutter pub get
flutter analyze --no-fatal-infos --no-fatal-warnings
flutter test
if [[ "${1:-}" == "--build" ]]; then
  flutter build ios --release --no-codesign
  test -d build/ios/iphoneos/Runner.app
  mkdir -p dist
  staging="$(mktemp -d)"
  mkdir -p "$staging/Payload"
  cp -R build/ios/iphoneos/Runner.app "$staging/Payload/"
  rm -f "$PWD/dist/PersonalAssistant.ipa"
  output="$PWD/dist/PersonalAssistant.ipa"
  (cd "$staging" && /usr/bin/zip -qry "$output" Payload)
  rm -rf "$staging"
  unzip -tq dist/PersonalAssistant.ipa
  echo "IPA do podpisania w AltStore Classic: dist/PersonalAssistant.ipa (nie samodzielny instalator)."
fi
