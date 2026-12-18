# Contributing to HP Scan

## Report a printer or a problem

Open an issue with the printer model, firmware version if known, macOS version, and the mode you tried. Tell us how many sheets you loaded, what you expected, what happened, and any error message. Successful tests on other models are useful too.

**Keep personal data out of public reports.** Remove serial numbers, UUIDs, IP addresses, hostnames, usernames, and document names. Avoid posting raw logs, device responses, scans, certificates, or screenshots with private details. Use synthetic examples for fixtures.

## Test without a printer

From the repository root on macOS with Apple’s Command Line Tools installed, run the smoke test.

```sh
./tests/smoke.sh
```

The script builds and signs a temporary app with dummy settings, checks the one-sided and two-sided XML requests, and tests feeder status and fault handling. It leaves your paired configuration alone.

## Test on hardware

Follow the [setup instructions](README.md#get-started). To check connectivity and feeder status without moving paper, run the following command.

```sh
"build/HP Scan.app/Contents/MacOS/HPScan" --check
```

Use two sheets of scrap paper. Mark the first sheet’s front and back **1** and **2**, and the second sheet’s front and back **3** and **4**. Draw an arrow toward the top of each page.

| Test | Expected result |
| --- | --- |
| Empty feeder | Choose a mode, then **Cancel scan**. Loading paper afterward should leave it untouched. |
| One side | One PDF with pages 1 and 3, in order. |
| Both sides | One PDF with pages 1, 2, 3, and 4, in order and upright. |
| Scan more stacks automatically | Load the sheets separately, waiting for each PDF to save. Expect two distinct files. Stop continuous scanning afterward. |

Check the files in **Documents → HP Scans**. Report unexpected rotation, missing backs, blank pages, or repeated scans.

## Submit a change

Keep each pull request focused. Explain the user-visible change, include relevant tests, and distinguish simulated results from hardware tests. If you change a scan request, mention the printer and firmware you tested and check both modes.

Review the staged diff before pushing. Keep `local/`, `build/`, configured app bundles, and test documents out of the repository. The build contains the paired printer’s connection settings.

## Optional GitHub Actions checks

Copy [the workflow template](docs/ci.yml.example) to `.github/workflows/ci.yml` in a repository where you can manage workflows. It uses read-only repository access to run `tests/check-tracked.sh` and `tests/smoke.sh` on macOS. Run both locally before pushing. The file check flags common sensitive filenames but cannot detect every identifier or private file.
