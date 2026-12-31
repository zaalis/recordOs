; The application used to be called Vision-Pro: it is replaced where it is, so
; that Windows keeps its firewall permission, and its old name disappears.
!define MUI_CUSTOMFUNCTION_GUIINIT RenamedInit
!define RING_ICON "${__FILEDIR__}\ring.ico"
!define RING_CLASS "RecordOS.Ring"

; Explorer reads the icons of files again.
!macro RingFilesChanged
  System::Call 'shell32::SHChangeNotify(i 0x08000000, i 0, p 0, p 0)'
!macroend

; Before the first page. Record OS 0.1 (October 2026) had another publisher: its
; entry is found by name, but it cannot be uninstalled from here ("Unable to
; uninstall!"). The entry goes away and the files are simply replaced.
Function RenamedInit
  ReadRegStr $0 HKCU "Software\vision-pro\Record OS" ""
  StrCmp $0 "" 0 renamed_done
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Record OS"
  IfFileExists "$LOCALAPPDATA\Vision-Pro\vision-pro.exe" 0 renamed_done
  StrCpy $INSTDIR "$LOCALAPPDATA\Vision-Pro"
  renamed_done:
FunctionEnd

!macro NSIS_HOOK_PREINSTALL
  ; A silent installation has no window, so nothing chose the folder yet.
  IfSilent 0 folder_done
  IfFileExists "$LOCALAPPDATA\Vision-Pro\vision-pro.exe" 0 folder_done
  StrCpy $INSTDIR "$LOCALAPPDATA\Vision-Pro"
  SetOutPath $INSTDIR
  folder_done:
!macroend

!macro NSIS_HOOK_POSTINSTALL
  ; Shared rings (.recordring) have their own icon and open here.
  SetOutPath $INSTDIR
  File "/oname=ring.ico" "${RING_ICON}"
  WriteRegStr HKCU "Software\Classes\.recordring" "" "${RING_CLASS}"
  WriteRegStr HKCU "Software\Classes\${RING_CLASS}" "" "Roue Record OS"
  WriteRegStr HKCU "Software\Classes\${RING_CLASS}\DefaultIcon" "" "$INSTDIR\ring.ico"
  WriteRegStr HKCU "Software\Classes\${RING_CLASS}\shell\open\command" "" '"$INSTDIR\${MAINBINARYNAME}.exe" "%1"'
  !insertmacro RingFilesChanged
  Delete "$DESKTOP\Vision-Pro.lnk"
  Delete "$SMPROGRAMS\Vision-Pro.lnk"
  DeleteRegKey HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\Vision-Pro"
  ; Start with Windows, if it was on.
  ReadRegStr $0 HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Vision-Pro"
  StrCmp $0 "" run_done
  WriteRegStr HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Record OS" $0
  DeleteRegValue HKCU "Software\Microsoft\Windows\CurrentVersion\Run" "Vision-Pro"
  run_done:
!macroend

!macro NSIS_HOOK_PREUNINSTALL
  Delete "$INSTDIR\ring.ico"
  DeleteRegKey HKCU "Software\Classes\.recordring"
  DeleteRegKey HKCU "Software\Classes\${RING_CLASS}"
  !insertmacro RingFilesChanged
!macroend
