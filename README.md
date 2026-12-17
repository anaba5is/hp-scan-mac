# HP Scan for Mac

Turn a stack of paper into one color PDF. Load the top feeder face up. Click the scanner icon in the Mac menu bar and choose **Scan One Side** or **Scan Both Sides**. Finder reveals the finished scan in **Documents → HP Scans**.

This independent macOS app uses the printer’s built-in eSCL (AirScan) service. It needs no HP account, cloud service, shared folder, or Mac password on the printer. It is not affiliated with HP.

## Compatibility

The reference printer is the **HP LaserJet Pro MFP M426fdw**. Its feeder produced a seven-page single-sided PDF at 300 dpi. In duplex trials, one sheet produced two PDF pages, and two sheets produced four. Other models need eSCL over HTTPS, feeder status reporting, and native PDF output. Two-sided scanning also requires a duplex feeder. A printer that supports two-sided printing may only scan one side at a time.

## Everyday use

- **Scan One Side** and **Scan Both Sides** each process one stack. If the feeder is empty the app waits up to five minutes. Choose **Stop Waiting** to cancel before scanning begins.
- **Open HP Scans** opens your destination folder.
- **Keep Scanning Stacks** is optional. Turn it on, then choose a side mode. Each new stack becomes a separate PDF. Stop continuous scanning before loading anything for copying or faxing.

There is no Dock window. The menu bar icon stays idle until you choose a scan. To show it at login, add the installed app to **System Settings → General → Login Items & Extensions**.

## Set up your printer

1. Connect the Mac and printer to the same trusted network. On the printer, tap the network icon and note its IPv4 address.
2. Install Apple’s Command Line Tools if needed with `xcode-select --install`.
3. Download and unzip the source from GitHub or clone the repository. In Terminal, open the project directory. Replace `PRINTER_IP` below with the address from the printer screen.

```sh
./configure.sh PRINTER_IP
./build.sh
open "build/HP Scan.app"
```

Allow **Local Network** and **Documents** access when macOS asks. For Spotlight access, copy the built app to your Applications folder.

Setup creates local configuration that Git ignores. The first connection trusts the address you enter. Pair only on a trusted network and verify the model shown. The app checks the printer’s identity and pins its HTTPS public key. If the IP address changes, you replace the printer or its public key changes, verify the device before configuring and building again. Keep your configured app and setup files private.

## Try a scan

Use two test sheets with large numbers 1 and 2 on the first sheet’s front and back, then 3 and 4 on the second. Mark the top edge of each side.

- **One-sided** should produce pages 1 and 3.
- **Two-sided** should produce pages 1, 2, 3, and 4. Check that each page is upright.

Leave the app open while the PDF downloads. Check the saved file before discarding originals. If macOS syncs your Documents folder to iCloud, your scans may sync too.

## Troubleshooting

- **Printer unavailable** — Wake the printer, confirm its address, and check System Settings → Privacy & Security → Local Network.
- **Waiting for paper** — Slide the pages into the top feeder until the printer detects them. Check for a jam or another active job.
- **Scan interrupted** — Check the printer screen and output folder before retrying. The app avoids repeating a scan request automatically. A partial download may remain as a hidden `.part` file.
- **Nothing saved** — Check available disk space and Documents access under Privacy & Security → Files & Folders.

## How it works

The app checks `ScannerCapabilities` and `ScannerStatus`, then submits an XML request to `ScanJobs`. The printer assembles the PDF and the app downloads it from the job’s `NextDocument` endpoint. macOS PDFKit checks that the file opens and has a readable last page before the app gives it a timestamped filename.

## Development

Run `./tests/smoke.sh` on macOS to build against a dummy configuration and check both XML requests without connecting to a scanner. The test runs in a temporary directory. After pairing, run `"build/HP Scan.app/Contents/MacOS/HPScan" --check` for a read-only feeder check. The standard build uses local ad hoc signing. Distribute the source, never a configured build.

The initial investigation used [node-hp-scan-to](https://github.com/manuc66/node-hp-scan-to) to detect feeder activity. This implementation communicates with eSCL directly using macOS tools and frameworks. It has no Node.js dependency.

## Contributing

To report compatibility or a bug, include the model, firmware version, macOS version, selected mode, expected and actual page counts, and any redacted error message. For code changes, describe how you tested the change and whether you used hardware or simulated responses.

Please keep scans, device identifiers, network addresses, certificates, local configuration, and built apps out of issues and pull requests. Use synthetic examples for tests.

## License

[MIT](LICENSE)
