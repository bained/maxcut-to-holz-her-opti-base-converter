# MaxCut → HOLZ-HER OPTI-BASE converter

Convert a **MaxCut** CSV export into a cut list that **HOLZ-HER OPTI-BASE**
can import, so a cutting service can load your parts without anyone retyping
dimensions.

Written in **AutoIt v3**. Windows GUI for everyday use, command line for
automation.

```
MaxCut export (CSV, 39 columns, UTF-8, quoted or unquoted fields)
  Input Panel;pm_Gryb.001;2531 mm;702 mm;1;...;Never;H3322 ST17...;1;...
  "Input Panel";"pm_Gryb.001";"2531 mm";"702 mm";"1";...   (both are accepted)
                        |
                        v   MaxCut2OptiBase.exe
OPTI-BASE cut list (13 columns, Windows-1251, CRLF, no BOM)
  ;2800x2070x18;2531;702;1;0;0.8;;;;;pm_Gryb.001;Test Client
```

---

## Why

Cutting services that run HOLZ-HER OPTI-BASE expect a very specific CSV:
13 columns, semicolon separated, Windows-1251, CRLF, no BOM, with a German
header row and a Cyrillic label row. Retyping a cut list by hand into that
format is slow and produces mistakes.

This tool reads what MaxCut already exports and writes exactly that file,
including the two things that are easy to get wrong:

- **grain direction** (`Drehbar` = 0 / 1)
- **one material per file** (a MaxCut job usually mixes decor and white)

---

## Requirements

| | |
|---|---|
| OS | Windows |
| To run | nothing — use the prebuilt `.exe` from [Releases](https://github.com/bained/maxcut-to-holz-her-opti-base-converter/releases) |
| To build | [AutoIt v3](https://www.autoitscript.com/site/autoit/downloads/) |
| To test | PowerShell 5.1+ (built into Windows) |

> **Note on code pages.** The OPTI-BASE output is Windows-1251 and is written
> with `Binary("0x..")`, never with `Chr()`. `Chr()` goes through the system
> ANSI code page, so on a machine that has the Windows option
> *"Beta: Use Unicode UTF-8 for worldwide language support"* enabled
> (ACP = 65001) it silently produces `?` for every Cyrillic letter. The
> current code is independent of both the AutoIt version and the system code
> page, so builds are byte-identical everywhere.

---

## Quick start

Download `MaxCut2OptiBase.exe` from the [Releases](https://github.com/bained/maxcut-to-holz-her-opti-base-converter/releases) page and run it.

1. **Browse...** — pick the MaxCut export (`.csv`).
   The **Material** dropdown unlocks automatically once the file is read.
2. **Material** — pick the material to convert (see [Materials](#materials)).
3. **Save as...** — where to write the OPTI-BASE file.
4. Set **Thickness** / **Sheet size** (`18`, `2800x2070` → `Mat = 2800x2070x18`).
5. Set **Client name** and **Edge marking** (e.g. `0.8`).
6. **Convert**.

The input file is **never modified**.

---

## Materials

A MaxCut job usually contains more than one board material — typically a wood
decor and a white. OPTI-BASE has a **single** `Mat` field per cut list, so
mixing materials in one file loses the decor.

The Material dropdown therefore:

- is **disabled** until a file is loaded;
- is filled in automatically after **Browse...**;
- **preselects** the material when the file contains only one;
- asks you to choose when there are several;
- **Rescan** re-reads the file if it changed on disk.

> With several materials, run the conversion **once per material**, saving to a
> different output file each time. The success dialog and the log show how many
> rows belonged to the other materials and were skipped.

---

## Grain direction (`Drehbar`)

| MaxCut `Can Rotate` | -> `Drehbar` | Meaning |
|---|---|---|
| `Never` | `0` | does not rotate, the part follows the grain |
| `AllowIfNoGrain` | `1` | may rotate |
| `AlwaysAllow` | `1` | may rotate |
| `Force` | `1` | may rotate |
| empty / unknown | `1` | may rotate |

**Only `Never` yields `0`.** Everything else is `1`.

`Flaenge` (the first dimension) always follows the grain, whether it is the
longer or the shorter side. MaxCut does not normalise Length/Width, so the two
files agree on orientation.

See [docs/Grain-direction-MaxCut.bg.md](docs/Grain-direction-MaxCut.bg.md) for
the full explanation, including the MaxCut rotation options and the
`Length`/`Width` trap.

---

## Column mapping

| OPTI-BASE | MaxCut | Notes |
|---|---|---|
| `Pos` | — | always empty |
| `Mat` | *(not taken)* | built as `Sheet` + `x` + `Thickness` |
| `Flaenge` | `Length` | `"2531 mm"` -> `2531` |
| `Fbreite` | `Width` | `"702 mm"` -> `702` |
| `Stueck` | `Quantity` | |
| `Drehbar` | `Can Rotate` | see above |
| `KaVoBez` | `Edging Length 1` | the **Edge marking** field |
| `KaHiBez` | `Edging Length 2` | the **Edge marking** field |
| `KaLiBez` | `Edging Width 1` | the **Edge marking** field |
| `KaReBez` | `Edging Width 2` | the **Edge marking** field |
| `Info1` | `Notes` | |
| `Info2` | `Name` | part name |
| `TeilBez` | — | client name (from the GUI) |

Rows are filtered by material — only the selected material reaches the file.

For the OPTI-BASE file format itself see
[docs/OPTI-BASE-CSV-format.bg.md](docs/OPTI-BASE-CSV-format.bg.md).


## Command line

```
MaxCut2OptiBase.exe  in.csv  out.csv  [thickness] [sheet] [edge] [client] [material]
```

```bat
:: one material
MaxCut2OptiBase.exe test\data\MaxCut_Export.csv out.csv 18 2800x2070 0.8 "Test Client" "W960 ST7 Classic White"
```

| Argument | Default | Notes |
|---|---|---|
| `thickness` | `18` | |
| `sheet` | `2800x2070` | |
| `edge` | `2` | `-` means "no edge" |
| `client` | *(empty)* | quote it if it contains spaces |
| `material` | *(empty)* | empty = convert **all** materials |

List the materials in a file without converting:

```bat
MaxCut2OptiBase.exe --list test\data\MaxCut_Export.csv
```

The log is written to `<output>.log` (the build has no console window).

| Exit code | Meaning |
|---|---|
| `0` | success |
| `101` | cannot read input |
| `102` | no MaxCut header found |
| `103` | cannot write output |
| `120` | `--list` failed |

---

## Building

```bat
build.bat
```

Produces `build\MaxCut2OptiBase.exe`. The script looks for AutoIt in
`V:\installed\autoit-v3`; set `AUTOIT_HOME` to override:

```bat
set AUTOIT_HOME=C:\Program Files (x86)\AutoIt3
build.bat
```

The build runs `Au3Check` first and stops on any error.

---

## Tests

```bat
test\run_tests.bat
```

71 assertions against `test\data\MaxCut_Export.csv`,
`test\data\MaxCut_Export_Quoted.csv` and
`test\data\MaxCut_Export_Quoted_Edge.csv`, covering:

- encoding is Windows-1251 with no BOM, line endings are CRLF
- 13 columns on the header rows and every data row
- `Drehbar` mapping for every `Can Rotate` value
- edge marking, client name, part name placement
- material filtering (19 wood + 12 white = 31, nothing lost or duplicated)
- **quoted** exports (3 materials, 39 rows) and escaped `""` quotes
- the input file is byte-identical after a run (SHA-256)

Set `AUTOIT_HOME` if AutoIt is not in the default location.

---

## Limitations

- **Edging is one value for all four sides.** MaxCut only flags "has an edge";
  if you need different edges per side, edit the output by hand.
- **`Mat` is one string for the whole file** (`2800x2070x18`). Material *names*
  from MaxCut are not carried over — that is why conversion is per material.
- **MaxCut column order is handled**, and so are both field styles MaxCut
  writes — unquoted (`Input Panel;np_vrl;...`) and fully quoted
  (`"Input Panel";"np_vrl, np_vrr";...`). Quotes are removed and `""` becomes a
  literal `"`, so a part name may contain commas.
- Multi-line fields (a part name with a real line break) are still not
  supported: each record must be on one line, as MaxCut exports it.

---

## Repository layout

```
src\MaxCut2OptiBase.au3     source
build.bat                   compile to build\MaxCut2OptiBase.exe
build\                      compiled exe (not tracked; use Releases)
test\run_tests.ps1          automated tests
test\run_tests.bat          wrapper
test\data\                  test inputs
docs\                       format and grain-direction notes (Bulgarian)
```

---

## License

[MIT](LICENSE)

---

<sub>Not affiliated with MaxCut Software or HOLZ-HER / WEINIG. Product names are
used only to describe compatibility.</sub>
