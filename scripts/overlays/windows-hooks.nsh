; 默认安装到纯英文目录，避免命令行工具（OCR、转写、PDF）在部分系统上读不到含中文的路径。
; 用户在界面里自选的目录保持不变；快捷方式和程序名称仍为「在案非诉工作台」。
;
; 新版本安装/升级时彻底接管旧版本：
; 1. 结束正在运行的旧程序及其本机服务（node.exe），避免文件占用和端口冲突；
; 2. 删除旧版本的本机服务目录（sidecar），新版本文件随后完整写入，不留任何旧文件；
; 3. 旧版本的数据目录（%APPDATA%\com.weilaibite.zaian.feisu）新版本不读取、不迁移。
;
; 主程序文件名为 Cargo 包名 zaian-desktop.exe（快捷方式显示名仍是产品名）。

!macro ZAIAN_KILL_OLD DIR
  nsExec::Exec 'taskkill /F /T /IM "zaian-desktop.exe"'
  Pop $0
  nsExec::Exec 'taskkill /F /T /IM "在案非诉工作台.exe"'
  Pop $0
  nsExec::Exec `powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "Get-CimInstance Win32_Process -Filter \"Name='node.exe'\" | Where-Object { $$_.ExecutablePath -and $$_.ExecutablePath.StartsWith('${DIR}\', [StringComparison]::OrdinalIgnoreCase) } | ForEach-Object { Stop-Process -Id $$_.ProcessId -Force }"`
  Pop $0
!macroend

!macro NSIS_HOOK_PREINSTALL
  ; 仅当安装器落在默认中文产品名路径时，改到纯英文 ZaiAnDesktop；用户自选目录不改
  ${If} $INSTDIR == "$LOCALAPPDATA\${PRODUCTNAME}"
    StrCpy $INSTDIR "$LOCALAPPDATA\ZaiAnDesktop"
  ${EndIf}
  !insertmacro ZAIAN_KILL_OLD "$LOCALAPPDATA\ZaiAnDesktop"
  !insertmacro ZAIAN_KILL_OLD "$LOCALAPPDATA\${PRODUCTNAME}"
  !insertmacro ZAIAN_KILL_OLD "$INSTDIR"
  ; 旧版装在用户自选目录时，按卸载登记里的位置一并结束并清掉旧本机服务
  ReadRegStr $R9 HKCU "Software\Microsoft\Windows\CurrentVersion\Uninstall\${PRODUCTNAME}" "InstallLocation"
  ${If} $R9 != ""
    !insertmacro ZAIAN_KILL_OLD "$R9"
  ${EndIf}
  Sleep 800
  ${If} $R9 != ""
    RMDir /r "$R9\sidecar"
  ${EndIf}
  RMDir /r "$INSTDIR\sidecar"
  RMDir /r "$LOCALAPPDATA\${PRODUCTNAME}\sidecar"
  RMDir "$LOCALAPPDATA\${PRODUCTNAME}"
  SetOutPath $INSTDIR
!macroend

!macro NSIS_HOOK_PREUNINSTALL
  !insertmacro ZAIAN_KILL_OLD "$INSTDIR"
  Sleep 800
!macroend

!macro NSIS_HOOK_POSTUNINSTALL
  RMDir /r "$INSTDIR\sidecar"
  ; 指向安装目录的纯英文路径联接（不含任何资料）
  nsExec::Exec `cmd /d /c for /d %D in ("%ProgramData%\ZaiAnDesktop\tools-*") do rmdir "%D"`
  Pop $0
!macroend
