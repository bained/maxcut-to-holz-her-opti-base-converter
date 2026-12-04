# Changelog

All notable changes to this project are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.0.0] - 2026-12-04

First public release.

### Added

- Converts a MaxCut CSV export into a HOLZ-HER OPTI-BASE cut list:
  13 columns, semicolon separated, Windows-1251, CRLF, no BOM.
- Two header rows, matching the format cutting services import: German column
  names on row 1, Cyrillic labels on row 2.
- Windows GUI: file pickers, thickness, sheet size, client name, edge marking.
- **Material selection** — the dropdown unlocks after a file is loaded and
  shows only the materials actually present. Parts of other materials are
  filtered out, because OPTI-BASE has a single `Mat` field per cut list.
- `Drehbar` mapping: `Never` → `0` (follows the grain), everything else → `1`.
- Edge marking is written verbatim into the four edge columns, only where
  MaxCut flagged an edge.
- Command line mode with an optional material argument, and `--list` to show
  the materials in a file without converting.
- 42 automated assertions covering encoding, structure, mapping, material
  filtering and input immutability.

### Notes

- Built with AutoIt v3 as a Windows GUI subsystem binary, so no console window
  appears. CLI mode writes its log to `<output>.log`.

[Unreleased]: https://github.com/bained/maxcut-to-holz-her-opti-base-converter/compare/v1.0.0...HEAD
[1.0.0]: https://github.com/bained/maxcut-to-holz-her-opti-base-converter/releases/tag/v1.0.0
