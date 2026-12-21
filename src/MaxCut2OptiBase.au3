#Region ;**** Directives created by AutoIt3Wrapper_GUI ****
#EndRegion ;**** Directives created by AutoIt3Wrapper_GUI ****
; =============================================================================
;  MaxCut2OptiBase.au3
;
;  Converts a MaxCut CSV export into a HOLZ-HER OPTI-BASE cut-list CSV file.
;
;  Input  : MaxCut export ("Sep=;" first line, 39 columns, UTF-8, "720 mm")
;  Output : OPTI-BASE CSV (13 columns, Windows-1251, CRLF, no BOM)
;
;  See README.md for the column mapping and the assumptions made.
;
;  Build : build.bat   (uses V:\installed\autoit-v3)
; =============================================================================

#include <ButtonConstants.au3>
#include <ComboConstants.au3>
#include <EditConstants.au3>
#include <FileConstants.au3>
#include <GUIConstantsEx.au3>
#include <StaticConstants.au3>
#include <WindowsConstants.au3>

Opt("MustDeclareVars", 1)

; --- OPTI-BASE header rows (row 1 Latin, row 2 Cyrillic labels) -------------
Global Const $OPTI_HEADER_LATIN = "Pos;Mat;Flaenge;Fbreite;Stueck;Drehbar;KaVoBez;KaHiBez;KaLiBez;KaReBez;Info1;Info2;TeilBez"
Global Const $OPTI_HEADER_CYR = ";;Дължина;Ширина;Брой;Въртене;Преден;Заден;Ляв;Десен;Инфо1;Инфо2;Име клиент"

; --- MaxCut column indices (0-based) ---------------------------------------
Global Const $MC_TYPE = 0
Global Const $MC_NAME = 1
Global Const $MC_LENGTH = 2
Global Const $MC_WIDTH = 3
Global Const $MC_QTY = 4
Global Const $MC_NOTES = 5
Global Const $MC_ROTATE = 6
Global Const $MC_MATERIAL = 7
Global Const $MC_EDG_L1 = 8
Global Const $MC_EDG_L2 = 9
Global Const $MC_EDG_W1 = 10
Global Const $MC_EDG_W2 = 11
Global Const $MC_INCL_OPT = 38

Global $g_sLog = ""
Global $g_bCli = False
Global $g_idIn, $g_idOut, $g_idThick, $g_idSheet, $g_idEdge, $g_idClient
Global $g_idGo, $g_idLog
Global $g_idMat, $g_idMatLbl, $g_idRescan, $g_idMatInfo
Global $g_aMaterials[1]        ; list of material names found in the last scan
Global $g_bScanned = False     ; has a file been scanned yet?

; ---- CLI mode -------------------------------------------------------------
; MaxCut2OptiBase.exe  in.csv  out.csv  [thickness]  [sheet]  [edgeCode]
; Prints progress to stdout and exits with code 0 (ok) or non-zero (error).
If $CmdLine[0] >= 2 Then
	_CommandLine()
	Exit
EndIf

_Main()

; =============================================================================
;  CLI mode (used for automated tests)
; =============================================================================
Func _CommandLine()
	Local $sIn = $CmdLine[1]

	; --- "list" mode: show the materials in a file and exit -----------------
	If $sIn = "--list" Then
		If $CmdLine[0] < 2 Then Exit(120)
		_LogOpen()
		Local $aM = _ScanMaterials($CmdLine[2])
		If @error Then
			_Log("ERROR: cannot read materials from " & $CmdLine[2])
			_LogFlush($CmdLine[2] & ".log")
			Exit(120)
		EndIf
		_Log(UBound($aM) & " material(s):")
		For $i = 0 To UBound($aM) - 1
			_Log("  [" & ($i + 1) & "] " & $aM[$i])
		Next
		_LogFlush($CmdLine[2] & ".log")
		Exit(0)
	EndIf

	Local $sOut = $CmdLine[2]
	Local $sThick = "18"
	Local $sSheet = "2800x2070"
	Local $sEdge = "2"
	Local $sClient = ""
	Local $sMaterial = ""
	If $CmdLine[0] >= 3 Then $sThick = $CmdLine[3]
	If $CmdLine[0] >= 4 Then $sSheet = $CmdLine[4]
	If $CmdLine[0] >= 5 Then $sEdge = $CmdLine[5]
	If $CmdLine[0] >= 6 Then $sClient = $CmdLine[6]
	If $CmdLine[0] >= 7 Then $sMaterial = $CmdLine[7]

	; Safety: an empty CLI argument cannot be passed reliably from every
	; shell (PowerShell drops ""), which would shift the client name into
	; the edge field. Edge markings are short tokens like "0.8", "2", "2mm";
	; anything longer or containing spaces is treated as a positional slip.
	If StringInStr($sEdge, " ") > 0 Or StringLen($sEdge) > 10 Then
		$sClient = $sEdge
		$sEdge = ""
	EndIf

	; "-" is the documented way to say "no edge marking" from the CLI
	If $sEdge = "-" Then $sEdge = ""

	_LogOpen()

	Local $iErr = 0
	Local $aRes = _ConvertFile($sIn, $sOut, $sSheet, $sThick, $sEdge, $sClient, $sMaterial, $iErr)

	If $iErr <> 0 Then
		_Log("RESULT: FAILED code=" & $iErr)
		_LogFlush($sOut & ".log")
		Exit(100 + $iErr)
	EndIf

	_Log("RESULT: OK rows=" & $aRes[0] & " pieces=" & $aRes[1] & " skipped=" & $aRes[2] & " otherMaterial=" & $aRes[4])
	_LogFlush($sOut & ".log")
	Exit(0)
EndFunc

Func _Main()
	Local $hGUI = GUICreate("MaxCut -> HOLZ-HER OPTI-BASE converter", 800, 660)

	; ---- 1. Files -----------------------------------------------------------
	GUICtrlCreateGroup(" 1. Files ", 10, 6, 780, 132)
	GUICtrlCreateLabel("MaxCut export (CSV):", 24, 34, 150, 20)
	$g_idIn = GUICtrlCreateInput("", 180, 31, 500, 22)
	Local $idInBtn = GUICtrlCreateButton("Browse...", 690, 30, 85, 24)

	GUICtrlCreateLabel("OPTI-BASE output (CSV):", 24, 64, 150, 20)
	$g_idOut = GUICtrlCreateInput("", 180, 61, 500, 22)
	Local $idOutBtn = GUICtrlCreateButton("Save as...", 690, 60, 85, 24)

	GUICtrlCreateLabel("Thickness (mm), all parts:", 24, 98, 150, 20)
	$g_idThick = GUICtrlCreateInput("18", 180, 95, 55, 22)
	GUICtrlCreateLabel("Sheet size:", 250, 98, 60, 20)
	$g_idSheet = GUICtrlCreateInput("2800x2070", 315, 95, 95, 22)
	GUICtrlCreateLabel("=> Mat = 2800x2070x18", 425, 98, 200, 20)
	GUICtrlCreateGroup("", -99, -99, 1, 1)

	; ---- 2. Material --------------------------------------------------------
	GUICtrlCreateGroup(" 2. Material ", 10, 145, 780, 82)
	$g_idMatLbl = GUICtrlCreateLabel("Material to convert:", 24, 172, 160, 20)
	$g_idMat = GUICtrlCreateCombo("", 190, 169, 400, 200, BitOR($CBS_DROPDOWNLIST, $WS_VSCROLL))
	GUICtrlSetState($g_idMat, $GUI_DISABLE)
	$g_idRescan = GUICtrlCreateButton("Rescan", 600, 168, 80, 24)
	GUICtrlSetState($g_idRescan, $GUI_DISABLE)
	$g_idMatInfo = GUICtrlCreateLabel("Load a MaxCut export to see its materials.", 24, 198, 740, 20)
	GUICtrlCreateGroup("", -99, -99, 1, 1)

	; ---- 3. Job details -----------------------------------------------------
	GUICtrlCreateGroup(" 3. Job details ", 10, 234, 780, 108)
	GUICtrlCreateLabel("Client name  (-> TeilBez):", 24, 261, 160, 20)
	$g_idClient = GUICtrlCreateInput("", 190, 258, 300, 22)

	GUICtrlCreateLabel("Edge marking:", 24, 291, 160, 20)
	$g_idEdge = GUICtrlCreateInput("", 190, 288, 90, 22)
	GUICtrlCreateLabel("e.g. 0.8  (written as-is into the four edge columns)", 290, 291, 380, 20)

	GUICtrlCreateLabel("Rotation:", 24, 319, 160, 20)
	GUICtrlCreateLabel("Never Rotate and empty -> 0 (locked, follows grain).  Anything else -> 1.", 190, 319, 560, 20)
	GUICtrlCreateGroup("", -99, -99, 1, 1)

	; ---- buttons ------------------------------------------------------------
	$g_idGo = GUICtrlCreateButton("&Convert", 10, 351, 140, 34)
	Local $idExit = GUICtrlCreateButton("E&xit", 160, 351, 90, 34)
	Local $idClear = GUICtrlCreateButton("Clear log", 260, 351, 90, 34)

	; ---- 4. Log -------------------------------------------------------------
	GUICtrlCreateGroup(" 4. Log ", 10, 395, 780, 300)
	$g_idLog = GUICtrlCreateEdit("", 20, 417, 760, 268, _
			BitOR($ES_MULTILINE, $ES_READONLY, $WS_VSCROLL, $ES_AUTOVSCROLL))
	GUICtrlSetFont($g_idLog, 9, 400, 0, "Consolas")
	GUICtrlCreateGroup("", -99, -99, 1, 1)

	Opt("GUIOnEventMode", 1)
	GUICtrlSetOnEvent($idInBtn, "_OnBrowseIn")
	GUICtrlSetOnEvent($idOutBtn, "_OnBrowseOut")
	GUICtrlSetOnEvent($g_idGo, "_OnConvert")
	GUICtrlSetOnEvent($idExit, "_OnExit")
	GUICtrlSetOnEvent($idClear, "_OnClear")
	GUICtrlSetOnEvent($g_idRescan, "_OnRescan")
	GUISetOnEvent($GUI_EVENT_CLOSE, "_OnExit")

	_Log("Ready.")
	_Log("1) pick the MaxCut export   2) pick the output file   3) fill the job details   4) Convert")
	_Log("")

	GUISetState(@SW_SHOW, $hGUI)
	While 1
		Sleep(50)
	WEnd
EndFunc

; =============================================================================
;  UI helpers
; =============================================================================
Func _OnExit()
	Exit
EndFunc

Func _OnClear()
	$g_sLog = ""
	GUICtrlSetData($g_idLog, "")
EndFunc

Func _Log($sLine)
	If $g_bCli Then
		; GUI build has no console, so CLI mode logs to "<output>.log"
		$g_sLog &= $sLine & @CRLF
		Return
	EndIf
	$g_sLog &= $sLine & @CRLF
	GUICtrlSetData($g_idLog, $g_sLog)
	GUICtrlSendMsg($g_idLog, 0x0115, 0, 0)
EndFunc

; Called from CLI mode: switches logging to a file next to the output.
Func _LogOpen()
	$g_bCli = True
	$g_sLog = ""
EndFunc

Func _LogFlush($sPath)
	If Not $g_bCli Then Return
	Local $h = FileOpen($sPath, $FO_OVERWRITE + $FO_UTF8)
	If $h = -1 Then Return
	FileWrite($h, $g_sLog)
	FileClose($h)
EndFunc

Func _MsgErr($sMsg)
	MsgBox(BitOR(16, 262144), "MaxCut2OptiBase", $sMsg)
EndFunc

Func _MsgInfo($sMsg)
	MsgBox(BitOR(64, 262144), "MaxCut2OptiBase", $sMsg)
EndFunc

Func _OnBrowseIn()
	Local $sStart = @ScriptDir
	Local $sCur = StringStripWS(GUICtrlRead($g_idIn), 3)
	If $sCur <> "" Then $sStart = _DirOf($sCur)

	Local $f = FileOpenDialog("Select the MaxCut export file", $sStart, _
			"CSV files (*.csv)|All files (*.*)", 1)
	If @error Then Return

	GUICtrlSetData($g_idIn, $f)
	; suggest "<input>_OPTIBASE.csv" beside the input
	Local $sOut = _DirOf($f) & _FileBase($f) & "_OPTIBASE.csv"
	GUICtrlSetData($g_idOut, $sOut)

	; scan the newly loaded file for its materials
	_RefreshMaterials(True)
EndFunc

Func _OnBrowseOut()
	Local $sStart = @ScriptDir
	Local $sIn = StringStripWS(GUICtrlRead($g_idIn), 3)
	If $sIn <> "" Then $sStart = _DirOf($sIn)

	Local $sDef = "OptiBase_CutList.csv"
	If $sIn <> "" Then $sDef = _FileBase($sIn) & "_OPTIBASE.csv"

	Local $f = FileSaveDialog("Save the OPTI-BASE cut list", $sStart, _
			"CSV files (*.csv)|All files (*.*)", 2, $sDef)
	If @error Then Return

	If _ExtOf($f) = "" Then $f &= ".csv"
	GUICtrlSetData($g_idOut, $f)
EndFunc

; --- small path helpers (avoid depending on File.au3 helpers) ---------------
Func _DirOf($sPath)
	Local $i = StringInStr($sPath, "\", 0, -1)
	If $i > 0 Then Return StringLeft($sPath, $i)
	Return ""
EndFunc

Func _FileBase($sPath)
	Local $i = StringInStr($sPath, "\", 0, -1)
	Local $sName = $sPath
	If $i > 0 Then $sName = StringMid($sPath, $i + 1)
	Local $d = StringInStr($sName, ".", 0, -1)
	If $d > 1 Then Return StringLeft($sName, $d - 1)
	Return $sName
EndFunc

Func _ExtOf($sPath)
	Local $i = StringInStr($sPath, "\", 0, -1)
	Local $sName = $sPath
	If $i > 0 Then $sName = StringMid($sPath, $i + 1)
	Local $d = StringInStr($sName, ".", 0, -1)
	If $d > 0 Then Return StringMid($sName, $d + 1)
	Return ""
EndFunc


; =============================================================================
;  Material dropdown handling
;  Disabled until a file is scanned. Enabled only when the file is loaded.
;  If exactly one material is found it is preselected (still shown, so the
;  user can see what will be converted).
; =============================================================================
Func _OnRescan()
	_RefreshMaterials(True)
EndFunc

; $bLogIt: also write to the log (False during silent startup checks)
Func _RefreshMaterials($bLogIt = True)
	Local $sIn = StringStripWS(GUICtrlRead($g_idIn), 3)

	; --- nothing to scan ---------------------------------------------------
	If $sIn = "" Or Not FileExists($sIn) Then
		$g_bScanned = False
		$g_aMaterials[0] = ""
		GUICtrlSetData($g_idMat, "")
		GUICtrlSetState($g_idMat, $GUI_DISABLE)
		GUICtrlSetState($g_idRescan, $GUI_DISABLE)
		GUICtrlSetData($g_idMatInfo, "Load a MaxCut export to see its materials.")
		Return
	EndIf

	Local $aMat = _ScanMaterials($sIn)
	Local $iErr = @error

	If $iErr <> 0 Or UBound($aMat) = 0 Then
		$g_bScanned = False
		GUICtrlSetData($g_idMat, "")
		GUICtrlSetState($g_idMat, $GUI_DISABLE)
		GUICtrlSetState($g_idRescan, $GUI_ENABLE)
		If $iErr = 2 Then
			GUICtrlSetData($g_idMatInfo, "No material found in this file.")
			If $bLogIt Then _Log("Material scan: no material found in this file.")
		Else
			GUICtrlSetData($g_idMatInfo, "Cannot read the material list from this file.")
			If $bLogIt Then _Log("Material scan FAILED - is this a MaxCut export?")
		EndIf
		Return
	EndIf

	; --- found something ---------------------------------------------------
	$g_bScanned = True
	$g_aMaterials = $aMat

	; build the dropdown text
	Local $sList = ""
	For $i = 0 To UBound($aMat) - 1
		If $i > 0 Then $sList &= "|"
		$sList &= $aMat[$i]
	Next
	GUICtrlSetData($g_idMat, $sList)

	; enable the controls
	GUICtrlSetState($g_idMat, $GUI_ENABLE)
	GUICtrlSetState($g_idRescan, $GUI_ENABLE)

	If UBound($aMat) = 1 Then
		; single material: preselect it
		GUICtrlSetData($g_idMat, $aMat[0])
		GUICtrlSetData($g_idMatInfo, "1 material in this file - all parts will be converted.")
		If $bLogIt Then
			_Log("Material scan: 1 material -> '" & $aMat[0] & "' (all parts)")
		EndIf
	Else
		; several materials: preselect the first, let the user choose
		GUICtrlSetData($g_idMat, $aMat[0])
		GUICtrlSetData($g_idMatInfo, UBound($aMat) & _
				" materials in this file - pick the one to convert (run once per material).")
		If $bLogIt Then
			_Log("Material scan: " & UBound($aMat) & " materials found.")
			For $i = 0 To UBound($aMat) - 1
				_Log("    - " & $aMat[$i])
			Next
			_Log("Pick ONE material in the dropdown; each material needs its own run.")
		EndIf
	EndIf
EndFunc


Func _OnConvert()
	Local $sIn = StringStripWS(GUICtrlRead($g_idIn), 3)
	Local $sOut = StringStripWS(GUICtrlRead($g_idOut), 3)
	Local $sThick = StringStripWS(GUICtrlRead($g_idThick), 3)
	Local $sSheet = StringStripWS(GUICtrlRead($g_idSheet), 3)
	Local $sEdge = StringStripWS(GUICtrlRead($g_idEdge), 3)
	Local $sClient = StringStripWS(GUICtrlRead($g_idClient), 3)
	Local $sMaterial = StringStripWS(GUICtrlRead($g_idMat), 3)

	If $sIn = "" Or Not FileExists($sIn) Then
		_MsgErr("Select a valid MaxCut export file.")
		Return
	EndIf
	If $sOut = "" Then
		_MsgErr("Choose where to save the OPTI-BASE file.")
		Return
	EndIf
	If $sIn = $sOut Then
		_MsgErr("The output must be a different file than the input." & @CRLF & _
				"The MaxCut file is never modified.")
		Return
	EndIf
	If $sSheet = "" Then
		_MsgErr("Sheet size is empty. Example: 2800x2070")
		Return
	EndIf
	If $sThick = "" Then
		_MsgErr("Thickness is empty. Example: 18")
		Return
	EndIf
	If Not $g_bScanned Then
		_MsgErr("No material list loaded yet." & @CRLF & @CRLF & _
				"Pick the MaxCut export with Browse... first," & @CRLF & _
				"or press Rescan if the file changed.")
		Return
	EndIf
	If $sMaterial = "" Then
		_MsgErr("Pick a material from the dropdown.")
		Return
	EndIf

	GUICtrlSetState($g_idGo, $GUI_DISABLE)
	_Log("")
	_Log("=== " & @YEAR & "-" & @MON & "-" & @MDAY & " " & @HOUR & ":" & @MIN & ":" & @SEC & " ===")
	_Log("Input : " & $sIn)
	_Log("Output: " & $sOut)

	Local $iErr = 0
	Local $aRes = _ConvertFile($sIn, $sOut, $sSheet, $sThick, $sEdge, $sClient, $sMaterial, $iErr)
	GUICtrlSetState($g_idGo, $GUI_ENABLE)

	If $iErr <> 0 Then
		_Log("FAILED (code " & $iErr & "). Check the log above.")
		Return
	EndIf

	_Log("")
	_Log("DONE.")
	_MsgInfo("Conversion finished." & @CRLF & @CRLF & _
			"Material     : " & $sMaterial & @CRLF & _
			"Rows written : " & $aRes[0] & @CRLF & _
			"Pieces total : " & $aRes[1] & @CRLF & _
			"Other material rows skipped : " & $aRes[4] & @CRLF & @CRLF & _
			"Saved to:" & @CRLF & $sOut)
EndFunc

; =============================================================================
;  MATERIAL SCAN
;  Reads the MaxCut export and returns the distinct material names.
;  Only rows that will actually be converted are counted (Input Panel rows
;  that are included in the optimisation and have valid dimensions).
;  Returns a 0-based array; sets @error = 1 if the file cannot be parsed.
; =============================================================================
Func _ScanMaterials($sPath)
	Local $aEmpty[0]
	Local $aLines = _ReadTextLines($sPath)
	If @error Then Return SetError(1, 0, $aEmpty)

	Local $iHdr = -1
	For $i = 0 To UBound($aLines) - 1
		If StringInStr($aLines[$i], "Type") > 0 And StringInStr($aLines[$i], "Length") > 0 Then
			$iHdr = $i
			ExitLoop
		EndIf
	Next
	If $iHdr < 0 Then Return SetError(1, 0, $aEmpty)

	Local $aHdr = _SplitFields($aLines[$iHdr])
	If UBound($aHdr) < 12 Then Return SetError(1, 0, $aEmpty)

	Local $iCType = _FindCol($aHdr, "Type", $MC_TYPE)
	Local $iCLen = _FindCol($aHdr, "Length", $MC_LENGTH)
	Local $iCWid = _FindCol($aHdr, "Width", $MC_WIDTH)
	Local $iCMat = _FindCol($aHdr, "Material", $MC_MATERIAL)
	Local $iCIncl = _FindCol($aHdr, "Include in Optimization", $MC_INCL_OPT)

	Local $sSeen = ""      ; "\n"-separated list of names, for de-duplication
	Local $aOut[0]

	For $i = $iHdr + 1 To UBound($aLines) - 1
		If StringStripWS($aLines[$i], 3) = "" Then ContinueLoop

		Local $aF = _SplitFields($aLines[$i])
		While UBound($aF) <= $iCIncl + 1
			ReDim $aF[UBound($aF) + 1]
			$aF[UBound($aF) - 1] = ""
		WEnd

		; must be a panel
		Local $sType = StringStripWS(_Fld($aF, $iCType), 3)
		If $sType <> "" And $sType <> "Input Panel" Then ContinueLoop

		; must be in the optimisation
		Local $sIncl = StringLower(StringStripWS(_Fld($aF, $iCIncl), 3))
		If $sIncl = "false" Or $sIncl = "0" Then ContinueLoop

		; must have usable dimensions
		If _ToNumber(_Fld($aF, $iCLen)) <= 0 Or _ToNumber(_Fld($aF, $iCWid)) <= 0 Then ContinueLoop

		Local $sName = _CleanText(_Fld($aF, $iCMat))
		If $sName = "" Then $sName = "(no material)"   ; keep it visible, never silent

		If StringInStr($sSeen, @LF & $sName & @LF) = 0 Then
			$sSeen &= @LF & $sName & @LF
			ReDim $aOut[UBound($aOut) + 1]
			$aOut[UBound($aOut) - 1] = $sName
		EndIf
	Next

	If UBound($aOut) = 0 Then Return SetError(2, 0, $aEmpty)
	Return $aOut
EndFunc

; =============================================================================
;  CORE CONVERSION
;  Returns [0]=rows written [1]=pieces [2]=rows skipped [3]=rows with edging
;  $iErrCode: 0 ok, 1 cannot read, 2 no header, 3 cannot write
; =============================================================================
Func _ConvertFile($sIn, $sOut, $sSheet, $sThick, $sEdge, $sClient, $sMaterial, ByRef $iErrCode)
	Local $aRet[5] = [0, 0, 0, 0, 0]
	$iErrCode = 0

	Local $aLines = _ReadTextLines($sIn)
	If @error Then
		$iErrCode = 1
		_Log("ERROR: cannot read input file.")
		Return $aRet
	EndIf
	_Log("Read " & UBound($aLines) & " line(s).")

	; MaxCut writes "Sep=;" as the first line when exported for Excel.
	Local $iHdr = -1
	For $i = 0 To UBound($aLines) - 1
		If StringInStr($aLines[$i], "Type") > 0 And StringInStr($aLines[$i], "Length") > 0 Then
			$iHdr = $i
			ExitLoop
		EndIf
	Next
	If $iHdr < 0 Then
		$iErrCode = 2
		_Log("ERROR: no MaxCut header row found.")
		Return $aRet
	EndIf

	Local $aHdr = _SplitFields($aLines[$iHdr])
	If UBound($aHdr) < 12 Then
		$iErrCode = 2
		_Log("ERROR: header has only " & UBound($aHdr) & " columns (need 12+).")
		Return $aRet
	EndIf
	_Log("Header at line " & ($iHdr + 1) & ", " & UBound($aHdr) & " columns.")

	; --- column detection (tolerates reordering) -------------------------
	Local $iCType = _FindCol($aHdr, "Type", $MC_TYPE)
	Local $iCName = _FindCol($aHdr, "Name", $MC_NAME)
	Local $iCLen = _FindCol($aHdr, "Length", $MC_LENGTH)
	Local $iCWid = _FindCol($aHdr, "Width", $MC_WIDTH)
	Local $iCQty = _FindCol($aHdr, "Quantity", $MC_QTY)
	Local $iCRot = _FindCol($aHdr, "Can Rotate", $MC_ROTATE)
	Local $iCMat = _FindCol($aHdr, "Material", $MC_MATERIAL)
	Local $iCE1 = _FindCol($aHdr, "Edging Length 1", $MC_EDG_L1)
	Local $iCE2 = _FindCol($aHdr, "Edging Length 2", $MC_EDG_L2)
	Local $iCE3 = _FindCol($aHdr, "Edging Width 1", $MC_EDG_W1)
	Local $iCE4 = _FindCol($aHdr, "Edging Width 2", $MC_EDG_W2)
	Local $iCIncl = _FindCol($aHdr, "Include in Optimization", $MC_INCL_OPT)
	Local $iCNotes = _FindCol($aHdr, "Notes", $MC_NOTES)

	; --- iterate data rows -----------------------------------------------
	Local $sBody = ""
	Local $iOut = 0, $iPieces = 0, $iSkip = 0, $iEdge = 0
	Local $iRNever = 0, $iRIfNoGrain = 0, $iRAllow = 0, $iRForce = 0, $iROther = 0
	Local $sSkipped = "", $iBadDim = 0, $iSkipMat = 0

	Local $sMat = StringStripWS($sSheet, 3) & "x" & StringStripWS($sThick, 3)
	_Log("Mat = " & $sMat)
	If $sMaterial = "" Then
		_Log("Materials: ALL (no filter)")
	Else
		_Log("Materials: only '" & $sMaterial & "'")
	EndIf
	_Log("")

	For $i = $iHdr + 1 To UBound($aLines) - 1
		If StringStripWS($aLines[$i], 3) = "" Then ContinueLoop

		Local $aF = _SplitFields($aLines[$i])
		While UBound($aF) <= $iCIncl + 1
			ReDim $aF[UBound($aF) + 1]
			$aF[UBound($aF) - 1] = ""
		WEnd

		; only real panels
		Local $sType = StringStripWS(_Fld($aF, $iCType), 3)
		If $sType <> "" And $sType <> "Input Panel" Then
			$iSkip += 1
			$sSkipped &= "  line " & ($i + 1) & ": type '" & $sType & "'" & @CRLF
			ContinueLoop
		EndIf

		; respect "Include in Optimization"
		Local $sIncl = StringLower(StringStripWS(_Fld($aF, $iCIncl), 3))
		If $sIncl = "false" Or $sIncl = "0" Then
			$iSkip += 1
			$sSkipped &= "  line " & ($i + 1) & ": not in optimisation" & @CRLF
			ContinueLoop
		EndIf

		; --- material filter -----------------------------------------------
		; MaxCut jobs often mix decors (white + wood). Each material must go
		; into its own OPTI-BASE order, so parts of other materials are taken
		; out here. An empty $sMaterial means "take everything".
		Local $sRowMat = _CleanText(_Fld($aF, $iCMat))
		If $sRowMat = "" Then $sRowMat = "(no material)"
		If $sMaterial <> "" And $sRowMat <> $sMaterial Then
			$iSkipMat += 1
			ContinueLoop
		EndIf

		; dimensions -- MaxCut writes "720 mm"
		Local $dLen = _ToNumber(_Fld($aF, $iCLen))
		Local $dWid = _ToNumber(_Fld($aF, $iCWid))
		If $dLen <= 0 Or $dWid <= 0 Then
			$iSkip += 1
			$iBadDim += 1
			$sSkipped &= "  line " & ($i + 1) & ": bad dimensions (" & _
					_Fld($aF, $iCLen) & " x " & _Fld($aF, $iCWid) & ")" & @CRLF
			ContinueLoop
		EndIf

		Local $iQty = Int(_ToNumber(_Fld($aF, $iCQty)))
		If $iQty < 1 Then $iQty = 1

		; --- Drehbar -----------------------------------------------------
		; 0 = does NOT rotate, follows the grain
		; 1 = may be rotated
		;
		; By definition only "Never Rotate" is locked (0). Everything else --
		; AllowIfNoGrain, AlwaysAllow, Force, empty or unknown -- becomes 1.
		Local $sRot = StringLower(StringStripWS(_Fld($aF, $iCRot), 3))
		Local $sDrehbar = "1"
		Switch $sRot
			Case "never"
				$sDrehbar = "0"
				$iRNever += 1
			Case "allowifnograin"
				$iRIfNoGrain += 1
			Case "alwaysallow"
				$iRAllow += 1
			Case "force"
				$iRForce += 1
			Case Else
				; empty / unknown -> 1 (rotatable)
				$iROther += 1
		EndSwitch

		; --- edges ------------------------------------------------------
		; MaxCut just flags "1"; OPTI-BASE wants its own code from the user.
		Local $sE1 = "", $sE2 = "", $sE3 = "", $sE4 = ""
		If $sEdge <> "" Then
			If StringStripWS(_Fld($aF, $iCE1), 3) <> "" Then $sE1 = $sEdge
			If StringStripWS(_Fld($aF, $iCE2), 3) <> "" Then $sE2 = $sEdge
			If StringStripWS(_Fld($aF, $iCE3), 3) <> "" Then $sE3 = $sEdge
			If StringStripWS(_Fld($aF, $iCE4), 3) <> "" Then $sE4 = $sEdge
		EndIf
		If $sE1 & $sE2 & $sE3 & $sE4 <> "" Then $iEdge += 1

		Local $sName = _CleanText(_Fld($aF, $iCName))
		Local $sNotes = _CleanText(_Fld($aF, $iCNotes))
		Local $sMatName = _CleanText(_Fld($aF, $iCMat))

		; --- assemble the 13 OPTI-BASE columns --------------------------
		; Pos;Mat;Flaenge;Fbreite;Stueck;Drehbar;KaVo;KaHi;KaLi;KaRe;Info1;Info2;TeilBez
		Local $aOut[13]
		$aOut[0] = ""            ; Pos
		$aOut[1] = $sMat         ; Mat
		$aOut[2] = _Num($dLen)   ; Flaenge
		$aOut[3] = _Num($dWid)   ; Fbreite
		$aOut[4] = String($iQty) ; Stueck
		$aOut[5] = $sDrehbar     ; Drehbar
		$aOut[6] = $sE1          ; KaVoBez
		$aOut[7] = $sE2          ; KaHiBez
		$aOut[8] = $sE3          ; KaLiBez
		$aOut[9] = $sE4          ; KaReBez
		$aOut[10] = $sNotes      ; Info1
		$aOut[11] = $sName       ; Info2   <- part name
		$aOut[12] = $sClient     ; TeilBez <- client name

		For $k = 0 To 12
			$aOut[$k] = _Sanitize($aOut[$k])
		Next

		$sBody &= _JoinArr($aOut) & @CRLF
		$iOut += 1
		$iPieces += $iQty
	Next

	; --- write the file ----------------------------------------------------
	Local $sAll = $OPTI_HEADER_LATIN & @CRLF & $OPTI_HEADER_CYR & @CRLF & $sBody
	If Not _WriteCp1251($sOut, $sAll) Then
		$iErrCode = 3
		_Log("ERROR: cannot write output file.")
		Return $aRet
	EndIf

	; --- report ------------------------------------------------------------
	_Log("Rows in      : " & ($iOut + $iSkip))
	_Log("Rows written : " & $iOut)
	_Log("Pieces       : " & $iPieces)
	If $iSkip > 0 Then
		_Log("Rows skipped : " & $iSkip)
		_Log($sSkipped)
	EndIf

	_Log("")
	_Log("Rotation (Drehbar):")
	_Log("  Never          -> 0  locked   (" & $iRNever & ")")
	_Log("  AllowIfNoGrain -> 1  rotatable(" & $iRIfNoGrain & ")")
	_Log("  AlwaysAllow    -> 1  rotatable(" & $iRAllow & ")")
	_Log("  Force          -> 1  rotatable(" & $iRForce & ")")
	If $iROther > 0 Then
		_Log("  empty/other    -> 1  rotatable(" & $iROther & ")")
	EndIf

	_Log("")
	If $sEdge = "" Then
		_Log("Edging: edge field is empty -> nothing written to the edge columns.")
	Else
		_Log("Edging: '" & $sEdge & "' written on " & $iEdge & " row(s).")
	EndIf
	If $sClient = "" Then
		_Log("Client: (empty) -> TeilBez is left blank.")
	Else
		_Log("Client: " & $sClient & "  (-> TeilBez)")
	EndIf

	If $iSkipMat > 0 Then
		_Log("")
		_Log("Filtered out " & $iSkipMat & " row(s) belonging to other materials.")
	EndIf

	$aRet[0] = $iOut
	$aRet[1] = $iPieces
	$aRet[2] = $iSkip
	$aRet[3] = $iEdge
	$aRet[4] = $iSkipMat
	Return $aRet
EndFunc

; =============================================================================
;  HELPERS
; =============================================================================
; Splits one CSV line on ';' into a 0-based array of field values.
;
; MaxCut exports come in two flavours:
;   unquoted : Input Panel;np_vrl;1527 mm;347 mm;...
;   quoted   : "Input Panel";"np_vrl, np_vrr";"1527 mm";"347 mm";...
;
; The quoted flavour is what MaxCut writes when a part name or note contains
; a comma, and it is also what the Excel-friendly "Sep=;" export produces.
; Without removing the surrounding quotes every field keeps them, so
; Type reads as `"Input Panel"` and no row matches -- the converter reports
; "no material found in this file" and writes 0 rows.
;
; Rules implemented (the RFC 4180 subset MaxCut actually emits):
;   - a field may be wrapped in double quotes
;   - "" inside a quoted field is a literal quote
;   - a quoted field may contain ';' and ',' unchanged
;   - whitespace outside the quotes is not significant
Func _SplitFields($sLine)
	Local $aOut[0]
	Local $n = StringLen($sLine)
	Local $i = 1

	If $sLine = "" Then
		ReDim $aOut[1]
		$aOut[0] = ""
		Return $aOut
	EndIf

	While $i <= $n + 1
		Local $sField = ""

		If $i <= $n And StringMid($sLine, $i, 1) = '"' Then
			; --- quoted field -------------------------------------------
			$i += 1
			While $i <= $n
				Local $c = StringMid($sLine, $i, 1)
				If $c = '"' Then
					If $i < $n And StringMid($sLine, $i + 1, 1) = '"' Then
						$sField &= '"'
						$i += 2
					Else
						$i += 1     ; closing quote
						ExitLoop
					EndIf
				Else
					$sField &= $c
					$i += 1
				EndIf
			WEnd
			; skip anything between the closing quote and the ';'
			While $i <= $n And StringMid($sLine, $i, 1) <> ';'
				$i += 1
			WEnd
		Else
			; --- plain field --------------------------------------------
			While $i <= $n And StringMid($sLine, $i, 1) <> ';'
				$sField &= StringMid($sLine, $i, 1)
				$i += 1
			WEnd
		EndIf

		ReDim $aOut[UBound($aOut) + 1]
		$aOut[UBound($aOut) - 1] = $sField

		If $i > $n Then ExitLoop
		$i += 1          ; step over the ';'
		If $i > $n Then
			; trailing ';' -> one empty trailing field
			ReDim $aOut[UBound($aOut) + 1]
			$aOut[UBound($aOut) - 1] = ""
			ExitLoop
		EndIf
	WEnd

	Return $aOut
EndFunc

; Looks a column up by header text. The comparison is *exact* first, then a
; longest-match fallback, so that "Material" cannot be shadowed by the
; later "Material Tag" column (a plain substring search would match it).
Func _FindCol(ByRef $aHdr, $sNeedle, $iFallback)
	Local $sN = StringLower(StringStripWS($sNeedle, 3))
	Local $i

	; 1) exact header match
	For $i = 0 To UBound($aHdr) - 1
		If StringLower(StringStripWS($aHdr[$i], 3)) = $sN Then Return $i
	Next

	; 2) exact match ignoring a trailing worksheet/format suffix
	;    e.g. "Can Rotate (https://...)" for the needle "Can Rotate"
	For $i = 0 To UBound($aHdr) - 1
		Local $sH = StringLower(StringStripWS($aHdr[$i], 3))
		If StringLeft($sH, StringLen($sN) + 1) = $sN & " " Then Return $i
	Next

	; 3) substring match, but pick the *shortest* header that contains the
	;    needle, so "Material" wins over "Material Tag"
	Local $iBest = -1, $iBestLen = 0
	For $i = 0 To UBound($aHdr) - 1
		Local $sH = StringLower(StringStripWS($aHdr[$i], 3))
		If StringInStr($sH, $sN) > 0 Then
			If $iBest < 0 Or StringLen($sH) < $iBestLen Then
				$iBest = $i
				$iBestLen = StringLen($sH)
			EndIf
		EndIf
	Next
	If $iBest >= 0 Then Return $iBest

	Return $iFallback
EndFunc

Func _Fld(ByRef $aF, $i)
	If $i < 0 Or $i >= UBound($aF) Then Return ""
	Return $aF[$i]
EndFunc

; "720 mm" -> 720 ; "1 234 mm" -> 1234 ; "1.234" -> 1234 (thousands) ; "12.5" -> 12.5
Func _ToNumber($sVal)
	Local $s = StringStripWS($sVal, 3)
	If $s = "" Then Return 0
	$s = StringRegExpReplace($s, "[^0-9\.,\-]", "")
	If $s = "" Then Return 0
	; If both separators exist, the last one is the decimal separator
	Local $iComma = StringInStr($s, ",", 0, -1)
	Local $iDot = StringInStr($s, ".", 0, -1)
	If $iComma > 0 And $iDot > 0 Then
		If $iComma > $iDot Then
			$s = StringReplace($s, ".", "")
			$s = StringReplace($s, ",", ".")
		Else
			$s = StringReplace($s, ",", "")
		EndIf
	ElseIf $iComma > 0 Then
		; 1,5 or 1,234 ?
		Local $sTail = StringMid($s, $iComma + 1)
		If StringLen($sTail) = 3 And StringInStr($s, ",", 0, 2) = 0 And StringLen(StringRegExpReplace($s, "[^0-9]", "")) > 4 Then
			$s = StringReplace($s, ",", "")
		Else
			$s = StringReplace($s, ",", ".")
		EndIf
	EndIf
	If Not StringIsFloat($s) Then
		If Not StringIsInt($s) Then Return 0
	EndIf
	Return Number($s)
EndFunc

; 720 -> "720", 720.5 -> "720.5"
Func _Num($d)
	If Abs($d - Int($d)) < 0.0001 Then Return String(Int($d))
	Return StringFormat("%.2f", $d)
EndFunc

; OPTI-BASE is ';' separated: a field must never contain ';', CR or LF
Func _Sanitize($s)
	$s = StringReplace($s, ";", ",")
	$s = StringReplace($s, @CR, " ")
	$s = StringReplace($s, @LF, " ")
	Return StringStripWS($s, 7)
EndFunc

Func _CleanText($s)
	Return _Sanitize(StringStripWS($s, 7))
EndFunc

Func _JoinArr(ByRef $a)
	Local $s = ""
	For $i = 0 To UBound($a) - 1
		If $i > 0 Then $s &= ";"
		$s &= $a[$i]
	Next
	Return $s
EndFunc



; =============================================================================
;  I/O
; =============================================================================

; Reads a text file, returns a 0-based array of lines.
; Handles UTF-8 (with/without BOM), UTF-16 LE/BE and plain ASCII/ANSI.
Func _ReadTextLines($sPath)
	Local $aEmpty[0]
	Local $h = FileOpen($sPath, $FO_READ + $FO_BINARY)
	If $h = -1 Then Return SetError(1, 0, $aEmpty)

	Local $bData = FileRead($h)
	FileClose($h)
	If @error Then Return SetError(2, 0, $aEmpty)
	If BinaryLen($bData) = 0 Then Return SetError(3, 0, $aEmpty)

	Local $sText = ""

	If BinaryMid($bData, 1, 2) = Binary("0xFFFE") Then
		; UTF-16 LE -> create a wchar buffer from offset 3
		Local $nLen = BinaryLen($bData) - 2
		Local $tW = DllStructCreate("wchar[" & ($nLen / 2 + 1) & "]")
		Local $tS = DllStructCreate("byte[" & $nLen & "]")
		DllStructSetData($tS, 1, BinaryMid($bData, 3))
		DllStructSetData(DllStructCreate("byte[" & $nLen & "]", DllStructGetPtr($tW)), 1, DllStructGetData($tS, 1))
		$sText = DllStructGetData($tW, 1)
	ElseIf BinaryMid($bData, 1, 2) = Binary("0xFEFF") Then
		; UTF-16 BE -> byte-swap the payload, then read as LE
		Local $nLen = BinaryLen($bData) - 2
		Local $tS = DllStructCreate("byte[" & $nLen & "]")
		DllStructSetData($tS, 1, BinaryMid($bData, 3))
		Local $bSwapped = Binary("")
		For $i = 1 To $nLen - 1 Step 2
			$bSwapped &= BinaryMid(DllStructGetData($tS, 1), $i + 1, 1)
			$bSwapped &= BinaryMid(DllStructGetData($tS, 1), $i, 1)
		Next
		Local $tW = DllStructCreate("wchar[" & ($nLen / 2 + 1) & "]")
		Local $tT = DllStructCreate("byte[" & $nLen & "]")
		DllStructSetData($tT, 1, $bSwapped)
		DllStructSetData(DllStructCreate("byte[" & $nLen & "]", DllStructGetPtr($tW)), 1, DllStructGetData($tT, 1))
		$sText = DllStructGetData($tW, 1)
	Else
		Local $iOff = 0
		If BinaryMid($bData, 1, 3) = Binary("0xEFBBBF") Then $iOff = 3
		Local $nLen = BinaryLen($bData) - $iOff
		Local $tC = DllStructCreate("char[" & ($nLen + 1) & "]")
		Local $tS = DllStructCreate("byte[" & $nLen & "]")
		DllStructSetData($tS, 1, BinaryMid($bData, $iOff + 1))
		DllStructSetData(DllStructCreate("byte[" & $nLen & "]", DllStructGetPtr($tC)), 1, DllStructGetData($tS, 1))
		$sText = DllStructGetData($tC, 1)
	EndIf

	$sText = StringReplace($sText, @CRLF, @LF)
	$sText = StringReplace($sText, @CR, @LF)

	Local $aLines = StringSplit($sText, @LF, 2)
	If UBound($aLines) > 0 Then
		If $aLines[UBound($aLines) - 1] = "" Then
			ReDim $aLines[UBound($aLines) - 1]
		EndIf
	EndIf
	Return $aLines
EndFunc

; Writes text encoded as Windows-1251, CRLF, no BOM. True on success.
;
; NOTE: do not build the bytes with Chr(). Chr(n) is interpreted through the
; system ANSI code page (Opt("ACP")), so on a machine that has the
; "Beta: Use Unicode UTF-8 for worldwide language support" option enabled
; (ACP = 65001) Chr(0xC4) is not the byte 0xC4 but U+FFFD, and the whole file
; turns into "?". Binary("0xC4") always yields the literal byte 0xC4,
; independent of the locale. The OPTI-BASE file must be byte-exact.
Func _WriteCp1251($sPath, $sText)
	Local $bOut = Binary("")
	Local $n = StringLen($sText)
	For $i = 1 To $n
		Local $u = AscW(StringMid($sText, $i, 1))
		If $u < 0 Then $u += 65536
		Local $iByte = _ToCp1251($u)
		$bOut &= Binary("0x" & Hex($iByte, 2))
	Next

	Local $h = FileOpen($sPath, $FO_OVERWRITE + $FO_BINARY)
	If $h = -1 Then Return False
	FileWrite($h, $bOut)
	FileClose($h)
	Return True
EndFunc

; Unicode codepoint -> Windows-1251 byte
Func _ToCp1251($u)
	If $u < 0x80 Then Return $u
	If $u >= 0x0410 And $u <= 0x044F Then Return 0xC0 + ($u - 0x0410)  ; А..я
	If $u = 0x0401 Then Return 0xA8                                  ; Ё
	If $u = 0x0451 Then Return 0xB8                                  ; ё
	Switch $u
		Case 0x2013
			Return 0x96  ; en dash
		Case 0x2014
			Return 0x97  ; em dash
		Case 0x2018
			Return 0x91
		Case 0x2019
			Return 0x92
		Case 0x201C
			Return 0x93
		Case 0x201D
			Return 0x94
		Case 0x2022
			Return 0x95  ; bullet
		Case 0x2026
			Return 0x85  ; ellipsis
		Case 0x2116
			Return 0xB9  ; №
		Case 0x00A0
			Return 0x20  ; nbsp
	EndSwitch
	Return 0x3F                                                      ; '?'
EndFunc
