# HP Scan for Mac

Scan a stack of pages into one color PDF from the macOS menu bar. Review, zoom, scroll and rename the file after scanning. No HP account or cloud service is required.

Tested with the **HP LaserJet Pro MFP M426fdw**. Other printers need eSCL over HTTPS, a document feeder and native PDF support. Compatibility varies by model.

## Get started

1. [Download the source](https://github.com/anaba5is/hp-scan-mac/archive/refs/heads/main.zip) and unzip it. If needed, install Apple’s Command Line Tools with `xcode-select --install`.
2. Run `setup.command` on a trusted network. Enter the IPv4 address on the printer display and confirm the model.
3. Open **HP Scan**. Click its menu bar icon and choose **Scan one side** or **Scan both sides**.

PDFs are saved in **Documents → HP Scans** before review. Repeated names get a number. Keep the configured app and `local/` folder private.

[Preview](docs/ready.png) · [Contribute](CONTRIBUTING.md) · [Report a problem](https://github.com/anaba5is/hp-scan-mac/issues/new/choose) · [Security](SECURITY.md) · [MIT license](LICENSE)

Independent project, unaffiliated with HP.
