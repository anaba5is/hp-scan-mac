#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
echo "HP Scan for Mac"
echo "Connect to the same trusted network as the printer."
echo "Tap the network icon on the printer to find its IPv4 address."
read -r -p "Printer address: " ip
if ! ./configure.sh "$ip"; then
  echo "Could not pair. Check the address, wake the printer and confirm eSCL over HTTPS is on."
  exit 1
fi
read -r -p "Is that your printer? [y/N] " answer
case "$answer" in y|Y|yes|YES) ;; *) echo "Stopped before building."; exit 0;; esac
if ! ./build.sh; then
  echo "Build failed. Check that Apple’s Command Line Tools are installed."
  exit 1
fi
echo "Open HP Scan in Finder, then click the scanner in your menu bar."
open -R "$PWD/build/HP Scan.app"
