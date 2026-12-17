#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
shopt -s nocasematch

# Inspect the index, including files force-added despite .gitignore.
git ls-files -z | while IFS= read -r -d '' file; do
  case "/$file" in
    */local/*|*/build/*|*.app/*|*/device.txt|*.pem|*.key|*.p12|*.pfx|*.crt|*.cer|*.pdf|*.part|*.log|*.jpg|*.jpeg|*.tif|*.tiff|*/.env|*/.DS_Store)
      echo 'A tracked file may contain local pairing details, credentials, scan data or a build. Check git ls-files.' >&2
      exit 1
      ;;
  esac
done
