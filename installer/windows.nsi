; The setup of Halden Tower for Windows 10 and 11, one file: HaldenTower-X.Y.Z-Setup.exe. tools/release.sh windows builds it with makensis (NSIS 3) on any system:
;   makensis -DVERSION=0.3.0 -DFROM=folder_with_the_game -DMB=1200 -DOUT=HaldenTower-0.3.0-Setup.exe installer/windows.nsi
;
; Everything goes to %LOCALAPPDATA%\Programs\Halden Tower, for this user alone, without administrator rights. Run it again and it updates: the new version is unpacked beside the old
; one, and only then the two are swapped. If anything fails before that, the old version stays. Saved games lie elsewhere (%APPDATA%\Godot\app_userdata\Halden Tower) and are not touched;
; the uninstaller asks before it deletes them.
;   Setup.exe             with its pages
;   Setup.exe /UPDATE     from the button in the game: waits until the game has closed, shows only the progress, opens the game again
;   Setup.exe /S          without a word, does not open the game; exit code 0 = done, 2 = nothing was changed, 5 = the game is open. /D=C:\folder (last, without quotes) names another place
Unicode true
!ifndef VERSION | FROM | OUT | MB
  !error "windows.nsi: tools/release.sh windows tells it VERSION, FROM, OUT and MB"
!endif
!define NAME "Halden Tower"
!define PROGRAM "Halden Tower.exe"
!define KEY "Software\Microsoft\Windows\CurrentVersion\Uninstall\HaldenTower"
!define SAVES "$APPDATA\Godot\app_userdata\Halden Tower"
!define PAGE "https://github.com/UltraPheonix/atcgame"
; What lies in the folder of the game. tools/release.sh stops when the export holds anything else.
!macro Things ACTION
  !insertmacro ${ACTION} "Halden Tower.exe"
  !insertmacro ${ACTION} "Halden Tower.pck"
  !insertmacro ${ACTION} "voices"
  !insertmacro ${ACTION} "CREDITS.md"
  !insertmacro ${ACTION} "NOTICES.txt"
!macroend

Name "${NAME}"
OutFile "${OUT}"
InstallDir "$LOCALAPPDATA\Programs\${NAME}"
InstallDirRegKey HKCU "${KEY}" "InstallLocation"
RequestExecutionLevel user
ManifestDPIAware true
ManifestSupportedOS all
SetCompressor lzma                    ; not /SOLID: then the whole game would be unpacked twice, the first time into the folder for temporary files
SetCompressorDictSize 32
CRCCheck on                           ; a damaged file says so instead of installing something broken
BrandingText "${NAME} ${VERSION}"
VIProductVersion "${VERSION}.0"
VIAddVersionKey "ProductName" "${NAME}"
VIAddVersionKey "ProductVersion" "${VERSION}"
VIAddVersionKey "FileVersion" "${VERSION}"
VIAddVersionKey "FileDescription" "Setup of ${NAME}"
VIAddVersionKey "LegalCopyright" "Licences: see CREDITS.md and NOTICES.txt"

!include MUI2.nsh
!include LogicLib.nsh
!include FileFunc.nsh
!include WinVer.nsh
!include x64.nsh

Var Update        ; 1 = from the button in the game
Var Hello         ; the words of the first page
Var Room          ; megabytes that are free

!define MUI_ICON "windows.ico"
!define MUI_UNICON "windows.ico"
!define MUI_ABORTWARNING
!define MUI_WELCOMEFINISHPAGE_BITMAP "windows_side.bmp"
!define MUI_WELCOMEFINISHPAGE_BITMAP_STRETCH AspectFitHeight
!define MUI_WELCOMEPAGE_TITLE "${NAME}"
!define MUI_WELCOMEPAGE_TEXT "$Hello"
!define MUI_PAGE_CUSTOMFUNCTION_PRE NoPage
!insertmacro MUI_PAGE_WELCOME
!define MUI_DIRECTORYPAGE_TEXT_TOP "The game goes into this folder. It belongs to you alone and needs no administrator."
!define MUI_PAGE_CUSTOMFUNCTION_PRE NoFolderPage
!define MUI_PAGE_CUSTOMFUNCTION_LEAVE FolderChosen
!insertmacro MUI_PAGE_DIRECTORY
!insertmacro MUI_PAGE_INSTFILES
!define MUI_FINISHPAGE_TITLE "Welcome to the tower"
!define MUI_FINISHPAGE_TEXT "${NAME} ${VERSION} is ready. You find it in the Start menu.$\r$\n$\r$\nThe first start takes longer, because your computer prepares the graphics."
!define MUI_FINISHPAGE_RUN "$INSTDIR\${PROGRAM}"
!define MUI_FINISHPAGE_RUN_TEXT "Start the game now"
!define MUI_FINISHPAGE_SHOWREADME
!define MUI_FINISHPAGE_SHOWREADME_TEXT "Put an icon on the desktop"
!define MUI_FINISHPAGE_SHOWREADME_NOTCHECKED
!define MUI_FINISHPAGE_SHOWREADME_FUNCTION DesktopIcon
!define MUI_PAGE_CUSTOMFUNCTION_PRE NoPage
!insertmacro MUI_PAGE_FINISH
!insertmacro MUI_UNPAGE_CONFIRM
!insertmacro MUI_UNPAGE_INSTFILES
!insertmacro MUI_LANGUAGE "English"

; ---------------------------------------------------------------- is the game open?  Windows lets nobody write to a program that is running.
!macro InUse FILE
  ${If} ${FileExists} "${FILE}"
    ClearErrors
    FileOpen $R1 "${FILE}" a
    ${If} ${Errors}
      StrCpy $R0 1
    ${Else}
      FileClose $R1
    ${EndIf}
  ${EndIf}
!macroend
!macro GameClosed UN
; asks until the game is closed. $R0 = 1 when it is not and the player gives up
Function ${UN}GameClosed
  StrCpy $R2 0
  again:
  StrCpy $R0 0
  !insertmacro InUse "$INSTDIR\${PROGRAM}"
  !insertmacro InUse "$INSTDIR\voices\voice_host.exe"
  ${If} $R0 = 1
    ${If} $R2 < $R3      ; half seconds of patience before anybody is asked
      IntOp $R2 $R2 + 1
      Sleep 500
      Goto again
    ${EndIf}
    MessageBox MB_RETRYCANCEL|MB_ICONINFORMATION "${NAME} is open. Please quit the game, then press Retry." /SD IDCANCEL IDRETRY again
  ${EndIf}
FunctionEnd
!macroend
!insertmacro GameClosed ""
!insertmacro GameClosed "un."

; ---------------------------------------------------------------- before the first page
Function .onInit
  SetShellVarContext current
  ${GetParameters} $R0
  StrCpy $Update 0
  ClearErrors
  ${GetOptions} $R0 "/UPDATE" $R1
  ${IfNot} ${Errors}
    StrCpy $Update 1
    SetAutoClose true
  ${EndIf}
  ${IfNot} ${RunningX64}
  ${OrIfNot} ${AtLeastWin10}
    MessageBox MB_OK|MB_ICONSTOP "${NAME} needs Windows 10 or 11 with 64 bits." /SD IDOK
    SetErrorLevel 2
    Quit
  ${EndIf}
  System::Call 'kernel32::CreateMutexW(p 0, i 0, w "HaldenTowerSetup") p .r1 ?e'
  Pop $R0
  ${If} $R0 = 183
    MessageBox MB_OK|MB_ICONINFORMATION "The setup of ${NAME} is already open." /SD IDOK
    SetErrorLevel 2
    Quit
  ${EndIf}
  ReadRegStr $R0 HKCU "${KEY}" "DisplayVersion"
  ${IfNot} ${FileExists} "$INSTDIR\${PROGRAM}"
    StrCpy $R0 ""
  ${EndIf}
  ${If} $R0 == ""
    StrCpy $Hello "This puts ${NAME} ${VERSION} on your computer: an airport, its tower, and you in it.$\r$\n$\r$\nIt needs about ${MB} MB, no administrator and no other programs. To remove it later, use Installed apps in the settings of Windows."
  ${ElseIf} $R0 == "${VERSION}"
    StrCpy $Hello "You already have version ${VERSION}. This puts it in place once more, for example to repair it.$\r$\n$\r$\nYour saved airport and your settings stay as they are."
  ${Else}
    StrCpy $Hello "You have version $R0. This puts version ${VERSION} in its place.$\r$\n$\r$\nYour saved airport and your settings stay as they are."
  ${EndIf}
  ${If} $Update = 0
    StrCpy $R3 0
    ${If} ${Silent}
      StrCpy $R3 4
    ${EndIf}
    Call GameClosed
    ${If} $R0 = 1
      SetErrorLevel 5
      Quit
    ${EndIf}
  ${EndIf}
FunctionEnd

Function NoPage
  ${If} $Update = 1
    Abort
  ${EndIf}
FunctionEnd
Function NoFolderPage      ; an update goes where the old version is
  ${If} $Update = 1
  ${OrIf} ${FileExists} "$INSTDIR\${PROGRAM}"
    Abort
  ${EndIf}
FunctionEnd
Function FolderChosen
  Call CanWrite
  ${If} $R0 = 0
    MessageBox MB_OK|MB_ICONEXCLAMATION "I can't write into $INSTDIR. Please choose another folder."
    Abort
  ${EndIf}
FunctionEnd
Function CanWrite      ; $R0 = 1 when a file can be made there
  StrCpy $R0 0
  CreateDirectory "$INSTDIR"
  ClearErrors
  FileOpen $R1 "$INSTDIR\new.txt" w
  ${IfNot} ${Errors}
    FileClose $R1
    Delete "$INSTDIR\new.txt"
    StrCpy $R0 1
  ${EndIf}
FunctionEnd

; ---------------------------------------------------------------- the swap
; Moves one thing and tries it for ten seconds: a virus scanner likes to look at new files, and as long as it does they cannot be moved.
!macro Move THIS THERE
  ${If} ${FileExists} "${THIS}"
    StrCpy $R2 0
    ${Do}
      ClearErrors
      Rename "${THIS}" "${THERE}"
      ${IfNot} ${Errors}
        ${ExitDo}
      ${EndIf}
      IntOp $R2 $R2 + 1
      Sleep 250
    ${LoopUntil} $R2 >= 40
    ${If} $R2 >= 40
      StrCpy $R0 1
    ${EndIf}
  ${EndIf}
!macroend
!macro PutAside THING
  ${If} $R0 = 0
    !insertmacro Move "$INSTDIR\${THING}" "$INSTDIR\old.tmp\${THING}"
  ${EndIf}
!macroend
!macro PutInPlace THING
  ${If} $R0 = 0
    !insertmacro Move "$INSTDIR\new.tmp\${THING}" "$INSTDIR\${THING}"
  ${EndIf}
!macroend
!macro PutBack THING
  ${If} ${FileExists} "$INSTDIR\old.tmp\${THING}"
    Delete "$INSTDIR\${THING}"
    RMDir /r "$INSTDIR\${THING}"
    Rename "$INSTDIR\old.tmp\${THING}" "$INSTDIR\${THING}"
  ${EndIf}
!macroend

Section
  ; room for the new version beside the old one
  ${GetRoot} "$INSTDIR" $R1
  ClearErrors
  ${DriveSpace} "$R1\" "/D=F /S=M" $Room
  ${IfNot} ${Errors}
  ${AndIf} $Room < ${MB}
    MessageBox MB_OK|MB_ICONSTOP "There is not enough free space: ${NAME} needs about ${MB} MB for the moment, and $Room MB are free. Nothing was changed." /SD IDOK
    SetErrorLevel 2
    Abort "Not enough free space."
  ${EndIf}
  Call CanWrite
  ${If} $R0 = 0
    MessageBox MB_OK|MB_ICONSTOP "I can't write into $INSTDIR. Nothing was changed." /SD IDOK
    SetErrorLevel 2
    Abort "The folder is write protected."
  ${EndIf}

  RMDir /r "$INSTDIR\new.tmp"
  ; an earlier setup that was cut off in the middle of the swap: its old files come back first
  ${If} ${FileExists} "$INSTDIR\old.tmp\*.*"
    !insertmacro Things PutBack
    RMDir /r "$INSTDIR\old.tmp"
  ${EndIf}
  DetailPrint "Unpacking version ${VERSION}. This can take a minute or two."
  SetDetailsPrint none
  SetOutPath "$INSTDIR\new.tmp"
  ClearErrors
  File /r "${FROM}/*"
  SetDetailsPrint both
  ${If} ${Errors}
    SetOutPath "$INSTDIR"
    RMDir /r "$INSTDIR\new.tmp"
    MessageBox MB_OK|MB_ICONSTOP "The files could not be written. The disk may be full. Nothing was changed." /SD IDOK
    SetErrorLevel 2
    Abort "The files could not be written."
  ${EndIf}
  SetOutPath "$INSTDIR"

  ${If} $Update = 1
    DetailPrint "Waiting until the game has closed."
  ${EndIf}
  StrCpy $R3 60
  Call GameClosed
  ${If} $R0 = 1
    RMDir /r "$INSTDIR\new.tmp"
    SetErrorLevel 5
    Abort "The game is still open. Nothing was changed."
  ${EndIf}

  DetailPrint "Putting the new version in place."
  StrCpy $R0 0
  CreateDirectory "$INSTDIR\old.tmp"
  !insertmacro Things PutAside
  !insertmacro Things PutInPlace
  ${If} $R0 = 1
    !insertmacro Things PutBack
    RMDir /r "$INSTDIR\new.tmp"
    RMDir "$INSTDIR\old.tmp"
    MessageBox MB_OK|MB_ICONSTOP "The files could not be swapped. A virus scanner may be holding them. The old version is still there." /SD IDOK
    SetErrorLevel 2
    Abort "The files could not be swapped."
  ${EndIf}
  RMDir /r "$INSTDIR\old.tmp"
  RMDir /r "$INSTDIR\new.tmp"

  WriteUninstaller "$INSTDIR\Uninstall.exe"
  CreateShortCut "$SMPROGRAMS\${NAME}.lnk" "$INSTDIR\${PROGRAM}" "" "" "" "" "" "An airport, its tower, and you in it"
  ; the game draws with Vulkan. A computer whose driver gets that wrong may do better with Direct3D
  CreateShortCut "$SMPROGRAMS\${NAME} (if the picture is wrong).lnk" "$INSTDIR\${PROGRAM}" "--rendering-driver d3d12" "" "" "" "" "The same game, drawn with Direct3D 12 instead of Vulkan"
  WriteRegStr HKCU "${KEY}" "DisplayName" "${NAME}"
  WriteRegStr HKCU "${KEY}" "DisplayVersion" "${VERSION}"
  WriteRegStr HKCU "${KEY}" "Publisher" "${NAME}"
  WriteRegStr HKCU "${KEY}" "DisplayIcon" "$INSTDIR\${PROGRAM}"
  WriteRegStr HKCU "${KEY}" "URLInfoAbout" "${PAGE}"
  WriteRegStr HKCU "${KEY}" "InstallLocation" "$INSTDIR"
  WriteRegStr HKCU "${KEY}" "UninstallString" '"$INSTDIR\Uninstall.exe"'
  WriteRegStr HKCU "${KEY}" "QuietUninstallString" '"$INSTDIR\Uninstall.exe" /S'
  WriteRegDWORD HKCU "${KEY}" "NoModify" 1
  WriteRegDWORD HKCU "${KEY}" "NoRepair" 1
  ${GetSize} "$INSTDIR" "/S=0K" $R0 $R1 $R2
  WriteRegDWORD HKCU "${KEY}" "EstimatedSize" $R0
  DetailPrint "Done."
SectionEnd

Function DesktopIcon
  CreateShortCut "$DESKTOP\${NAME}.lnk" "$INSTDIR\${PROGRAM}"
FunctionEnd
Function .onInstSuccess
  ${If} $Update = 1
    Exec '"$INSTDIR\${PROGRAM}"'
  ${EndIf}
FunctionEnd

; ---------------------------------------------------------------- remove
Function un.onInit
  SetShellVarContext current
  StrCpy $R3 0
  ${If} ${Silent}
    StrCpy $R3 4
  ${EndIf}
  Call un.GameClosed
  ${If} $R0 = 1
    SetErrorLevel 5
    Quit
  ${EndIf}
FunctionEnd
!macro Remove THING
  Delete "$INSTDIR\${THING}"
  RMDir /r "$INSTDIR\${THING}"
!macroend
Section "Uninstall"
  ; only what the setup has put there: whatever else lies in the folder stays
  !insertmacro Things Remove
  RMDir /r "$INSTDIR\new.tmp"
  RMDir /r "$INSTDIR\old.tmp"
  Delete "$INSTDIR\Uninstall.exe"
  SetOutPath "$TEMP"
  RMDir "$INSTDIR"
  Delete "$SMPROGRAMS\${NAME}.lnk"
  Delete "$SMPROGRAMS\${NAME} (if the picture is wrong).lnk"
  Delete "$DESKTOP\${NAME}.lnk"
  DeleteRegKey HKCU "${KEY}"
  ; what the game makes again by itself
  RMDir /r "${SAVES}\voice"
  RMDir /r "${SAVES}\update"
  RMDir /r "${SAVES}\shader_cache"
  RMDir /r "${SAVES}\vulkan"
  RMDir /r "${SAVES}\logs"
  ${If} ${FileExists} "${SAVES}\*.*"
    MessageBox MB_YESNO|MB_ICONQUESTION|MB_DEFBUTTON2 "Do you also want to delete your saved airport, your scores and your settings? You can't get them back." /SD IDNO IDNO keep
    RMDir /r "${SAVES}"
    keep:
  ${EndIf}
SectionEnd
