#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
umask 077
ip=${1:-}
if ! [[ "$ip" =~ ^[0-9]+[.][0-9]+[.][0-9]+[.][0-9]+$ ]] || ! printf '%s\n' "$ip" | awk -F. 'NF!=4{exit 1} {for(i=1;i<=4;i++)if($i!~/^[0-9]+$/ || $i>255)exit 1}'; then
 echo "Usage: ./configure.sh PRINTER_IPV4_ADDRESS" >&2
 exit 1
fi
mkdir -p local
tmp=$(mktemp -d local/setup.XXXXXX)
trap 'rm -f "$tmp/key.pem" "$tmp/caps.xml"; rmdir "$tmp"' EXIT
# First pairing trusts the printer address confirmed on the panel.
openssl s_client -connect "$ip:443" </dev/null 2>/dev/null | openssl x509 -pubkey -noout > "$tmp/key.pem"
curl -q --noproxy "*" -kfSs --pinnedpubkey "$tmp/key.pem" --max-time 12 "https://$ip/eSCL/ScannerCapabilities" > "$tmp/caps.xml"
if grep -q '<!DOCTYPE' "$tmp/caps.xml"; then
  echo "Unexpected printer response." >&2
  exit 1
fi
uuid=$(xmllint --nonet --xpath 'string(//*[local-name()="UUID"][1])' "$tmp/caps.xml")
model=$(xmllint --nonet --xpath 'string(//*[local-name()="MakeAndModel"][1])' "$tmp/caps.xml")
[[ "$uuid" =~ ^[A-Za-z0-9:-]+$ ]] && grep -q 'application/pdf' "$tmp/caps.xml" || { echo 'Expected an eSCL printer with UUID and native PDF support.'; exit 1; }
printf '%s\n%s\n' "$ip" "$uuid" > local/device.txt
mv "$tmp/key.pem" local/key.pem
echo "Configured $model. Check this matches your printer before building."
