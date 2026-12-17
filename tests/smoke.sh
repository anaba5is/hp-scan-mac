#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
dir=$(mktemp -d)
trap 'rm -rf "$dir"' EXIT
cp -R src resources tests build.sh "$dir"
cd "$dir"
mkdir local
printf '127.0.0.1\nTEST-UUID\n' > local/device.txt
echo placeholder > local/key.pem
for file in resources/{ticket,duplex}.xml; do
  xmllint --noout "$file"
  grep -q '>Feeder<' "$file"
  grep -q '>application/pdf<' "$file"
done
grep -q '<scan:Duplex>false</scan:Duplex>' resources/ticket.xml
sed 's/>false</>true</' resources/ticket.xml | cmp - resources/duplex.xml
./build.sh
app='build/HP Scan.app'
test "$(plutil -extract LSUIElement raw "$app/Contents/Info.plist")" = true
cmp local/device.txt "$app/Contents/Resources/device.txt"
echo "Build, signing and scan ticket checks passed."
tools=/Library/Developer/CommandLineTools
if [[ -x "$tools/usr/bin/clang" ]]; then
 compiler=("$tools/usr/bin/clang" -isysroot "$tools/SDKs/MacOSX.sdk" -B"$tools/usr/bin")
else
 compiler=(xcrun clang)
fi
"${compiler[@]}" -fobjc-arc -framework Foundation -Isrc tests/status_test.m -o status-test
./status-test
echo 'Scanner state and fault checks passed.'
"${compiler[@]}" -fobjc-arc -framework Foundation -Isrc tests/names_test.m -o names-test
./names-test
