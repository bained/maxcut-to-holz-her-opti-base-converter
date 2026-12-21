# ===========================================================================
#  MaxCut2OptiBase - automated tests
#  Runs the converter against test\data\MaxCut_Export.csv and verifies output.
#  The input file is never modified (hash is checked before/after).
# ===========================================================================
$ErrorActionPreference = 'Stop'

# Repo root = one level above this script (test\ -> repo root)
$root    = Split-Path -Parent $PSScriptRoot
$tool    = Join-Path $root 'src\MaxCut2OptiBase.au3'
$input   = Join-Path $PSScriptRoot 'data\MaxCut_Export.csv'
$outFile = Join-Path $PSScriptRoot 'out_test.csv'

# AutoIt location: AUTOIT_HOME env var, else the newest known portable copy,
# falling back to the older one so existing machines keep working.
$autoit = $env:AUTOIT_HOME
if ([string]::IsNullOrWhiteSpace($autoit)) {
    $candidates = @('V:\installed\AutoIt_ v3.3.18.0', 'V:\installed\autoit-v3')
    $autoit = $candidates | Where-Object { Test-Path (Join-Path $_ 'AutoIt3.exe') } | Select-Object -First 1
}
$autoit = Join-Path $autoit 'AutoIt3.exe'

$fail = 0
function Check($name, $cond, $detail) {
    if ($cond) {
        Write-Host ("  PASS  " + $name) -ForegroundColor Green
    } else {
        Write-Host ("  FAIL  " + $name + "   " + $detail) -ForegroundColor Red
        $script:fail++
    }
}

Write-Host "=== MaxCut2OptiBase tests ===" -ForegroundColor Cyan
Write-Host ""

# --- preconditions ---------------------------------------------------------
Check "input file exists" (Test-Path $input) $input
Check "AutoIt exists"     (Test-Path $autoit) $autoit

$hashBefore = (Get-FileHash $input -Algorithm SHA256).Hash

# --- run -------------------------------------------------------------------
if (Test-Path $outFile) { Remove-Item $outFile -Force }

$WOOD  = 'H3322 ST17 Light Natural Rovato Oak'
$WHITE = 'W960 ST7 Classic White'

$output = & $autoit $tool $input $outFile '18' '2800x2070' '0.8' 'Test Client' $WOOD 2>&1 | Out-String
$exit   = $LASTEXITCODE
Write-Host ""
Write-Host $output.Trim()
Write-Host ""

Check "exit code 0" ($exit -eq 0) "exit=$exit"
Check "output file created" (Test-Path $outFile) $outFile

# --- input untouched -------------------------------------------------------
$hashAfter = (Get-FileHash $input -Algorithm SHA256).Hash
Check "input file NOT modified" ($hashBefore -eq $hashAfter) "hash changed!"

if (-not (Test-Path $outFile)) {
    Write-Host ""
    Write-Host "Cannot continue without output." -ForegroundColor Red
    exit 1
}

# --- structure -------------------------------------------------------------
$bytes = [System.IO.File]::ReadAllBytes($outFile)
Check "no UTF-8 BOM" (-not ($bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB)) "BOM found"

$text = [System.Text.Encoding]::GetEncoding(1251).GetString($bytes)
$rows = $text -split "`r`n" | Where-Object { $_ -ne '' }

Check "21 lines (2 header + 19 wood data)" ($rows.Count -eq 21) "got $($rows.Count)"

# CRLF only, no bare LF
$crlf = ([regex]::Matches($text, "`r`n")).Count
$lf   = ([regex]::Matches($text, "`n")).Count
Check "all line endings are CRLF" ($crlf -eq $lf) "crlf=$crlf lf=$lf"

Check "header1 has 13 columns" ($rows[0].Split(';').Count -eq 13) "got $($rows[0].Split(';').Count)"
Check "header2 has 13 columns" ($rows[1].Split(';').Count -eq 13) "got $($rows[1].Split(';').Count)"

Check "header1 is Latin" `
    ($rows[0] -eq 'Pos;Mat;Flaenge;Fbreite;Stueck;Drehbar;KaVoBez;KaHiBez;KaLiBez;KaReBez;Info1;Info2;TeilBez') `
    $rows[0]

# header2 must be Cyrillic encoded in cp1251, not UTF-8 and not '?'.
# Check by byte signature instead of a literal (avoids .ps1 encoding issues):
# cp1251 "Дължина" = C4 FA EB E6 E8 ED E0
$hdr2Bytes = $bytes[($text.IndexOf(';;') + 2)..($text.IndexOf(';;') + 8)]
$expected1251 = @(0xC4, 0xFA, 0xEB, 0xE6, 0xE8, 0xED, 0xE0)
$hdrOk = $true
for ($i = 0; $i -lt 7; $i++) {
    if ($hdr2Bytes[$i] -ne $expected1251[$i]) { $hdrOk = $false }
}
Check "header2 Cyrillic is cp1251 (Dulzhina)" $hdrOk (($hdr2Bytes | ForEach-Object { $_.ToString('X2') }) -join ' ')

$badCols = 0
for ($i = 2; $i -lt $rows.Count; $i++) {
    if ($rows[$i].Split(';').Count -ne 13) { $badCols++ }
}
Check "every data row has 13 columns" ($badCols -eq 0) "$badCols bad row(s)"

# --- Mat -------------------------------------------------------------------
$badMat = 0
for ($i = 2; $i -lt $rows.Count; $i++) {
    if ($rows[$i].Split(';')[1] -ne '2800x2070x18') { $badMat++ }
}
Check "Mat = 2800x2070x18 on all rows" ($badMat -eq 0) "$badMat wrong"

# --- piece count -----------------------------------------------------------
$pieces = 0
for ($i = 2; $i -lt $rows.Count; $i++) { $pieces += [int]$rows[$i].Split(';')[4] }
Check "total pieces = 29 (wood only)" ($pieces -eq 29) "got $pieces"

# --- Drehbar mapping (wood material only) ---------------------------------
# 0 = locked (follows grain), 1 = rotatable
# Only "Never" -> 0. Everything else -> 1.
# Wood rows: Never=5, AllowIfNoGrain=10, AlwaysAllow=4  (total 19)
$locked = 0; $rot = 0
for ($i = 2; $i -lt $rows.Count; $i++) {
    $d = $rows[$i].Split(';')[5]
    if ($d -eq '0') { $locked++ }
    elseif ($d -eq '1') { $rot++ }
}
Check "5 rows locked = 0 (Never only)"          ($locked -eq 5)  "got $locked"
Check "14 rows rotatable = 1 (everything else)" ($rot -eq 14)   "got $rot"

# spot-check: AlwaysAllow -> 1
$m = $rows | Where-Object { $_ -match 'Ned_m_top' }
Check "Ned_m_top (AlwaysAllow) is 1" (($null -ne $m) -and $m.Split(';')[5] -eq '1') "$m"

# spot-check: AllowIfNoGrain -> 1 (changed!)
$m = $rows | Where-Object { $_ -match 'pm_Gryb.001' }
Check "pm_Gryb.001 (AllowIfNoGrain) is 1" (($null -ne $m) -and $m.Split(';')[5] -eq '1') "$m"

# spot-check: Never -> 0
$n = $rows | Where-Object { $_ -match 'np_vrl' }
Check "np_vrl (Never) is 0" (($null -ne $n) -and $n.Split(';')[5] -eq '0') "$n"

# --- edges -----------------------------------------------------------------
# Edge field is written verbatim (here "0.8") wherever MaxCut marked an edge.
$n = $rows | Where-Object { $_ -match 'mk_vr1' }
Check "mk_vr1 has all 4 edges = 0.8" `
    ($n.Split(';')[6] -eq '0.8' -and $n.Split(';')[7] -eq '0.8' -and `
     $n.Split(';')[8] -eq '0.8' -and $n.Split(';')[9] -eq '0.8') $n

$n = $rows | Where-Object { $_ -match 'Ned_m_hor' }
Check "Ned_m_hor (wood, no edges) -> no edges" `
    (($null -ne $n) -and $n.Split(';')[6] -eq '' -and $n.Split(';')[7] -eq '' -and `
     $n.Split(';')[8] -eq '' -and $n.Split(';')[9] -eq '') "$n"

# --- material filter: no white parts may leak into the wood output --------
# White parts in this file: np_ls, p_ls, p_top, p_ls.001, np_rft, p_st1,
# p_ch1bottom, p_ch1ls, p_ch1back, p_stena, ned_stena, Ned_raft
$whiteLeak = $rows | Where-Object {
    $_ -match 'np_ls|p_ls\b|p_ls\.001|p_top|np_rft|p_st1|p_ch1bottom|p_ch1ls|p_ch1back|p_stena|ned_stena|Ned_raft'
}
Check "no white-material parts in the wood output" ($null -eq $whiteLeak) ($whiteLeak -join ' | ')

# --- client name -> TeilBez ------------------------------------------------
$badClient = 0
for ($i = 2; $i -lt $rows.Count; $i++) {
    if ($rows[$i].Split(';')[12] -ne 'Test Client') { $badClient++ }
}
Check "TeilBez = client name on all rows" ($badClient -eq 0) "$badClient wrong"

# --- part name -> Info2 ----------------------------------------------------
$n = $rows | Where-Object { $_ -match 'np_vrl' }
Check "Info2 = part name" ($n.Split(';')[11] -eq 'np_vrl, np_vrr') $n

# Info1 (Notes) must stay empty since MaxCut Notes are empty
$n = $rows | Where-Object { $_ -match 'np_vrl' }
Check "Info1 (notes) empty" ($n.Split(';')[10] -eq '') $n

# --- Length/Width preservation --------------------------------------------
# Ned_raft is WHITE (300 x 2300) and is checked further down, against the
# white run (the wood run is produced earlier in this script).
$n = $rows | Where-Object { $_ -match 'Ned_raft' }
Check "Ned_raft is not in the wood run" ($null -eq $n) "$n"

# --- names with commas survive: checked against the white run further down
# (p_top is a white part, and $rows3 is built later in this script)

# --- Info2 vs TeilBez must not be swapped ---------------------------------
$n = $rows | Where-Object { $_ -match 'Ned_m_top' }
Check "Ned_m_top: Info2=name, TeilBez=client" `
    (($n.Split(';')[11] -eq 'Ned_m_top') -and ($n.Split(';')[12] -eq 'Test Client')) $n

# --- second run: the OTHER material (white) -------------------------------
$outFile3 = Join-Path $PSScriptRoot 'out_white.csv'
if (Test-Path $outFile3) { Remove-Item $outFile3 -Force }
& $autoit $tool $input $outFile3 '18' '2800x2070' '-' 'Client X' $WHITE 2>&1 | Out-Null
$text3 = [System.Text.Encoding]::GetEncoding(1251).GetString([System.IO.File]::ReadAllBytes($outFile3))
$rows3 = $text3 -split "`r`n" | Where-Object { $_ -ne '' }

Check "white run: 12 data rows" (($rows3.Count - 2) -eq 12) "got $($rows3.Count - 2)"

$wPieces = 0
for ($i = 2; $i -lt $rows3.Count; $i++) { $wPieces += [int]$rows3[$i].Split(';')[4] }
Check "white run: 29 pieces" ($wPieces -eq 29) "got $wPieces"

$n = $rows3 | Where-Object { $_ -match 'np_ls' }
Check "white run contains np_ls" ($null -ne $n) "missing"

$w = $rows3 | Where-Object { $_ -match 'Ned_m_top|mk_vr1|pm_Gryb|np_vrl' }
Check "white run has no wood parts" ($null -eq $w) ($w -join ' | ')

Check "white run: empty edge field -> no edges" `
    ($n.Split(';')[6] -eq '' -and $n.Split(';')[7] -eq '' -and `
     $n.Split(';')[8] -eq '' -and $n.Split(';')[9] -eq '') $n
Check "white run: client name applied" (($null -ne $n) -and $n.Split(';')[12] -eq 'Client X') "$n"

# --- Length/Width preserved: Ned_raft is white (300 wide, 2300 long) ------
$n = $rows3 | Where-Object { $_ -match 'Ned_raft' }
Check "Ned_raft (white) keeps Length=300 Width=2300" `
    (($null -ne $n) -and $n.Split(';')[2] -eq '300' -and $n.Split(';')[3] -eq '2300') "$n"

# --- names with commas survive -------------------------------------------
$n = $rows3 | Where-Object { $_ -match 'p_top' }
Check "name with commas preserved in Info2" `
    (($null -ne $n) -and $n.Split(';')[11] -eq 'p_top, np_bottom, np_rzd, np_top') "$n"

# --- wood + white must add up to the full job -----------------------------
Check "19 + 12 = 31 total source rows" ((($rows.Count - 2) + ($rows3.Count - 2)) -eq 31) `
    "wood=$($rows.Count - 2) white=$($rows3.Count - 2)"

# --- material scan (--list) -----------------------------------------------
$listLog = $input + '.log'
if (Test-Path $listLog) { Remove-Item $listLog -Force }
& $autoit $tool '--list' $input 2>&1 | Out-Null
Check "--list exits 0" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
Check "--list wrote a log" (Test-Path $listLog) $listLog
if (Test-Path $listLog) {
    $lt = Get-Content $listLog -Raw
    Check "--list reports 2 materials" ($lt -match '2 material') $lt.Trim()
    Check "--list finds the wood decor" ($lt -match 'H3322') ''
    Check "--list finds the white decor" ($lt -match 'W960') ''
}

# ===========================================================================
#  Quoted CSV exports
#  MaxCut also writes every field wrapped in double quotes:
#      "Input Panel";"np_vrl, np_vrr";"1527 mm";...
#  (this is what the Excel-friendly "Sep=;" export produces). The quotes used
#  to survive the split, so Type read as '"Input Panel"', no row matched and
#  the GUI said "no material found in this file". MaxCut_Export_Quoted.csv is
#  a real-world export in that format (3 materials, 39 rows).
# ===========================================================================
$qIn = Join-Path $PSScriptRoot 'data\MaxCut_Export_Quoted.csv'
Check "quoted input exists" (Test-Path $qIn) $qIn

$qHashBefore = (Get-FileHash $qIn -Algorithm SHA256).Hash

# --- --list on the quoted file --------------------------------------------
$qListLog = $qIn + '.log'
if (Test-Path $qListLog) { Remove-Item $qListLog -Force }
& $autoit $tool '--list' $qIn 2>&1 | Out-Null
Check "quoted --list exits 0" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
if (Test-Path $qListLog) {
    $ql = Get-Content $qListLog -Raw
    Check "quoted --list reports 3 materials" ($ql -match '3 material') $ql.Trim()
    Check "quoted --list finds cashmere" ($ql -match 'cashmere') ''
    Check "quoted --list finds H3146"    ($ql -match 'H3146')    ''
    Check "quoted --list finds Fazer"    ($ql -match 'Fazer')    ''
    Check "quoted --list reports no quotes" (-not ($ql -match '"')) $ql.Trim()
}

# --- convert every material of the quoted file ----------------------------
$qExpected = @{ 'cashmere' = 12; 'H3146' = 24; 'Fazer' = 3 }
$qTotal = 0
foreach ($mat in @('cashmere', 'H3146', 'Fazer')) {
    $qOut = Join-Path $PSScriptRoot ('out_quoted_' + $mat + '.csv')
    if (Test-Path $qOut) { Remove-Item $qOut -Force }

    & $autoit $tool $qIn $qOut '18' '2800x2070' '2' 'Luxor Client' $mat 2>&1 | Out-Null
    Check "quoted [$mat] exit code 0" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
    if (-not (Test-Path $qOut)) { Check "quoted [$mat] output created" $false $qOut; continue }

    $qRows = ([System.Text.Encoding]::GetEncoding(1251).GetString(
        [System.IO.File]::ReadAllBytes($qOut))) -split "`r`n" | Where-Object { $_ -ne '' }

    Check "quoted [$mat] $($qExpected[$mat]) data rows" `
        (($qRows.Count - 2) -eq $qExpected[$mat]) "got $($qRows.Count - 2)"
    $qTotal += ($qRows.Count - 2)

    # no double quotes may survive anywhere in the output
    Check "quoted [$mat] no stray quotes" (-not ($qRows -match '"')) ($qRows | Where-Object { $_ -match '"' })

    # every data row (the two header rows are 0 and 1) must carry the
    # sheet/thickness Mat and have exactly 13 columns
    $qData = @($qRows[2..($qRows.Count - 1)])
    $badMatQ = $qData | Where-Object { $_.Split(';').Count -ne 13 -or $_.Split(';')[1] -ne '2800x2070x18' }
    Check "quoted [$mat] 13 cols + Mat on all rows" ($null -eq $badMatQ) ($badMatQ -join ' | ')
}

Check "quoted: all 39 source rows accounted for" ($qTotal -eq 39) "got $qTotal"

# --- a part name containing commas must survive ---------------------------
$qTopOut = Join-Path $PSScriptRoot 'out_quoted_H3146.csv'
if (Test-Path $qTopOut) {
    $qTop = (([System.Text.Encoding]::GetEncoding(1251).GetString(
        [System.IO.File]::ReadAllBytes($qTopOut))) -split "`r`n" |
        Where-Object { $_ -match 'p_top' })
    Check "quoted: comma name preserved in Info2" `
        (($null -ne $qTop) -and $qTop.Split(';')[11] -eq 'p_top, np_bottom, np_rzd, np_top') "$qTop"
}

# --- a quoted, empty material must read as '' not '""' --------------------
# (guards the Material column against the later 'Material Tag' column)
$qMisMat = $qData | Where-Object { $_.Split(';')[1] -ne '2800x2070x18' }
Check "quoted: Material col not shadowed by Material Tag" ($null -eq $qMisMat) ($qMisMat -join ' | ')

# --- escaped quotes ("") inside a quoted field ----------------------------
# MaxCut_Export_Quoted_Edge.csv also has a "Material Tag" column holding
# "TAGONLY", so it doubles as a check that "Material" is picked, not the tag.
$eIn = Join-Path $PSScriptRoot 'data\MaxCut_Export_Quoted_Edge.csv'
$eOut = Join-Path $PSScriptRoot 'out_quoted_edge.csv'
if (Test-Path $eOut) { Remove-Item $eOut -Force }
& $autoit $tool $eIn $eOut '18' '2800x2070' '0.8' 'C' 'DEKOR X' 2>&1 | Out-Null
Check "quoted edge: exit code 0" ($LASTEXITCODE -eq 0) "exit=$LASTEXITCODE"
if (Test-Path $eOut) {
    $eRows = ([System.Text.Encoding]::GetEncoding(1251).GetString(
        [System.IO.File]::ReadAllBytes($eOut))) -split "`r`n" | Where-Object { $_ -ne '' }
    Check "quoted edge: 2 data rows" (($eRows.Count - 2) -eq 2) "got $($eRows.Count - 2)"

    $e1 = $eRows | Where-Object { $_ -match 'quoted' }
    Check "quoted edge: """" becomes a literal quote" `
        (($null -ne $e1) -and $e1.Split(';')[11] -eq 'a "quoted" name') "$e1"
    Check "quoted edge: Material column, not Material Tag" `
        (($null -ne $e1) -and $e1.Split(';')[11] -notmatch 'TAGONLY') "$e1"
    Check "quoted edge: Never -> 0, edge on KaVo only" `
        (($null -ne $e1) -and $e1.Split(';')[5] -eq '0' -and $e1.Split(';')[6] -eq '0.8' -and `
         $e1.Split(';')[7] -eq '') "$e1"

    $e2 = $eRows | Where-Object { $_.Split(';')[11] -eq 'd' }
    Check "quoted edge: AlwaysAllow -> 1, edge on KaHi only" `
        (($null -ne $e2) -and $e2.Split(';')[5] -eq '1' -and $e2.Split(';')[6] -eq '' -and `
         $e2.Split(';')[7] -eq '0.8') "$e2"
}

# --- input untouched -------------------------------------------------------
$qHashAfter = (Get-FileHash $qIn -Algorithm SHA256).Hash
Check "quoted input NOT modified" ($qHashBefore -eq $qHashAfter) "hash changed!"

Write-Host ""
if ($fail -eq 0) {
    Write-Host "ALL TESTS PASSED" -ForegroundColor Green
    exit 0
} else {
    Write-Host "$fail TEST(S) FAILED" -ForegroundColor Red
    exit 1
}
