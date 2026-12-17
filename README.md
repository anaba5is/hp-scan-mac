# HP Scan for Mac

Scan a stack of paper from the Mac menu bar. Choose **Scan one side** or **Scan both sides** and Finder reveals a single color PDF in **Documents → HP Scans**.

<p>
  <img src="docs/ready.png" width="320" alt="HP Scan menu with paper ready and one-sided and two-sided scan buttons">
  <img src="docs/offline.png" width="320" alt="HP Scan menu with guidance for reconnecting an offline printer">
</p>

*Simulated previews of the ready and offline states.*

## Will it work with my printer?

The **HP LaserJet Pro MFP M426fdw** produced a seven-page PDF in a one-sided test. In two-sided tests, one sheet produced two pages and two sheets produced four. Both modes use 300 dpi color.

Other models are unverified. The app uses the top document feeder and needs eSCL (AirScan) over HTTPS, feeder status reporting, a device UUID, and native PDF output. Two-sided scanning requires a duplex feeder. Some printers can print on both sides but scan only one.

## Set up once

1. Connect the printer and Mac to the same trusted network. Tap the printer’s network icon and note its IPv4 address.
2. [Download and unzip the source](https://github.com/anaba5is/hp-scan-mac/archive/refs/heads/main.zip) or clone this repository. Open Terminal in the project folder. If you need Apple’s Command Line Tools, run `xcode-select --install` and wait for installation to finish.
3. Double-click `setup.command` in Finder. Enter the address from your printer screen and confirm the model. When Finder reveals **HP Scan**, open it.
4. Allow **Local Network** and **Documents** access when prompted. Look for the scanner icon in the menu bar. HP Scan has no Dock window.

<details>
<summary>Prefer to set up in Terminal?</summary>

Replace `PRINTER_IP` with the address on the printer screen and run the following command.

```sh
./configure.sh PRINTER_IP
```

Check that the model shown matches your printer. Then build and open the app.

```sh
./build.sh
open "build/HP Scan.app"
```

</details>

To keep the app handy, copy `build/HP Scan.app` to Applications. You can add that copy to **System Settings → General → Login Items & Extensions**. Opening the app leaves it idle until you choose a scan mode.

## Scan a stack

1. Load the pages face up in the top feeder and click the scanner icon. The panel checks the printer and feeder while open.
2. Optionally type a **PDF name**, such as `Car insurance`. Leave it blank to use the date and time.
3. Choose **Scan one side** or **Scan both sides**. Finder selects your PDF when it’s ready.

The app adds `.pdf` and keeps existing files intact. If `Car insurance.pdf` already exists, the next file becomes `Car insurance 2.pdf`. Continuous mode reuses the name for that session. You can still rename any file in Finder.

You can also choose the mode first and load paper within five minutes. **Stop waiting** cancels before scanning begins.

For several separate PDFs, select **Keep scanning new stacks** before choosing a mode. Load the next stack after the previous PDF saves. **Choose Stop scanning stacks before copying or faxing** so the app won’t scan those pages too.

## Troubleshooting

| What you see | What to try |
| --- | --- |
| Offline | Wake the printer, check Wi-Fi and Local Network access, then click the refresh arrow. If the address changed, repeat setup and replace your installed copy. |
| Feeder empty | Slide the stack in until the printer detects it. Check the feeder cover and printer screen for a jam. |
| Two-sided mode unavailable | Try one-sided scanning. The printer must report duplex feeder support. |
| Scan interrupted | Check the printer and **Open HP Scans** before retrying. The app avoids resubmitting a scan automatically. A hidden `.part` file may remain after an interrupted transfer. |
| Cannot save | Check free disk space and **System Settings → Privacy & Security → Files & Folders** for Documents access. |

## Privacy and design

The app talks directly to the printer. No HP account, network share, or cloud service is required. If you sync Documents with iCloud or share the folder, those settings also apply to your scans.

The first setup trusts the address you enter. The app then checks the printer’s identity and pins its HTTPS public key. If the printer or key changes, verify the device before pairing again. Keep the configured app and the `local/` folder private.

The printer creates the PDF. The app retrieves it through eSCL and uses macOS PDFKit to check that the file opens and its last page is readable. The initial investigation used [node-hp-scan-to](https://github.com/manuc66/node-hp-scan-to) for feeder detection. The native app runs independently of Node.js.

[Report a printer or bug](https://github.com/anaba5is/hp-scan-mac/issues/new/choose) · [Contributing](CONTRIBUTING.md) · [Security](SECURITY.md) · [MIT license](LICENSE)

This is an independent project unaffiliated with HP.
