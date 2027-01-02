!macro customUnInstall
  ${ifNot} ${isUpdated}
    ; Remove only the saved desktop login. Local projects survive uninstall.
    Delete "$APPDATA\Puer\Client\Accounts\Login\desktop.bin"
    Delete "$APPDATA\Puer\Client\Accounts\Login\signed-out"
    RMDir "$APPDATA\Puer\Client\Accounts\Login"
  ${endIf}
!macroend
