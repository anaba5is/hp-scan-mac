#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
test -s local/device.txt && test -s local/key.pem || { echo 'Run ./configure.sh PRINTER_IP first.'; exit 1; }
app='build/HP Scan.app'
mkdir -p "$app/Contents/"{MacOS,Resources}
cp resources/Info.plist "$app/Contents/"
cp resources/*.xml local/{key.pem,device.txt} "$app/Contents/Resources/"
if test -f resources/Scan.icns; then cp resources/Scan.icns "$app/Contents/Resources/"; fi
tools=/Library/Developer/CommandLineTools
if [[ -x "$tools/usr/bin/clang" ]]; then
 compiler=("$tools/usr/bin/clang" -isysroot "$tools/SDKs/MacOSX.sdk" -B"$tools/usr/bin")
else
 compiler=(xcrun clang)
fi
"${compiler[@]}" -fobjc-arc -framework Cocoa -framework PDFKit -o "$app/Contents/MacOS/HPScan" src/main.m
codesign --force --sign - "$app"
codesign --verify --deep "$app"
