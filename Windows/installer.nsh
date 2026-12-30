!macro customUnInstall
  ${ifNot} ${isUpdated}
    ; Remove only the saved desktop login. Local projects survive uninstall.
    Delete "$APPDATA\PuerDesktop\Login\desktop.bin"
    Delete "$APPDATA\PuerDesktop\Login\signed-out"
    RMDir "$APPDATA\PuerDesktop\Login"
  ${endIf}
!macroend
