# Changelog

All notable changes to this project are documented here.
Format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/);
versions follow [Semantic Versioning](https://semver.org/).

## [Unreleased]

## [1.0.2] - 2026-12-21

### Fixed

- **A quoted MaxCut export produced "no material found in this file" and wrote
  0 rows.** MaxCut also exports every field wrapped in double quotes
  (`"Input Panel";"np_vrl, np_vrr";"1527 mm";...`) — the style produced by the
  Excel-friendly `Sep=;` export. The quotes survived the `;` split, so `Type`
  read as `"Input Panel"`, no row matched the `Input Panel` filter, and the
  material dropdown stayed empty ("Material scan: no material found in this
  file."). Fields are now parsed with a proper CSV splitter that strips the
  surrounding quotes and turns `""` into a literal `"`.
- **`Material` could be shadowed by the later `Material Tag` column.** The
  header lookup used a plain substring search, so a file without a `Material`
  column but with `Material Tag` resolved to the wrong column. The lookup now
  tries an exact match first, then a trailing-suffix match
  (`Can Rotate (https://...)`), then the shortest containing header.

### Added

- `test\data\MaxCut_Export_Quoted.csv` (a real-world 3-material, 39-row quoted
  export) and `test\data\MaxCut_Export_Quoted_Edge.csv` (escaped quotes and a
  `Material Tag` column), plus 29 assertions covering the quoted format
  (42 -> 71 in total).

## [1.0.1] - 2026-12-06

### Fixed

- **Windows-1251 output was wrong on machines using the UTF-8 beta option.**
  The Cyrillic header row came out as `;;пппппп;...` on any PC with
  *"Beta: Use Unicode UTF-8 for worldwide language support"* enabled
  (system ANSI code page 65001). The bytes were produced with `Chr()`, which
  resolves through the system code page; they are now produced with
  `Binary("0x..")`, which is independent of it. Output is byte-identical on
  every machine and AutoIt version.

### Changed

- CI uses the current major of every action (`checkout@v7`, `cache@v6`,
  `upload-artifact@v7`, `action-gh-release@v3`), all on Node 24. The Node 20
  deprecation warning is gone.
- The AutoIt setup download is cached, so the build no longer fails when
  autoitscript.com is slow or unreachable.
- `build.bat` and the test runner pick the newest portable AutoIt they find.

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

[Unreleased]: https://github.com/bained/maxcut-to-holz-her-opti-base-converter/compare/v1.0.2...HEAD
[1.0.2]: https://github.com/bained/maxcut-to-holz-her-opti-base-converter/compare/v1.0.1...v1.0.2
[1.0.1]: https://github.com/bained/maxcut-to-holz-her-opti-base-converter/compare/v1.0.0...v1.0.1
[1.0.0]: https://github.com/bained/maxcut-to-holz-her-opti-base-converter/releases/tag/v1.0.0
