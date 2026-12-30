; The application used to be called Vision-Pro: it is replaced where it is, so
; that Windows keeps its firewall permission, and its old name disappears.
!macro NSIS_HOOK_PREINSTALL
  IfFileExists "$LOCALAPPDATA\Vision-Pro\vision-pro.exe" 0 +3
    StrCpy $INSTDIR "$LOCALAPPDATA\Vision-Pro"
    SetOutPath $INSTDIR
!macroend

!macro NSIS_HOOK_POSTINSTALL
  Delete "$DESKTOP\Vision-Pro.lnk"
  Delete "$SMPROGRAMS\Vision-Pro.lnk"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Vision-Pro"
  ; Start with Windows, if it was on.
  ReadRegStr $0 HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Vision-Pro"
  StrCmp $0 "" +3
    WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Record OS" $0
    DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Vision-Pro"
!macroend
