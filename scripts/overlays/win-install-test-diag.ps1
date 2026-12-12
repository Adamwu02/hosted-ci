# Windows 安装 / 升级 / 卸载验收（在 windows-latest 上运行）
# 用法：pwsh win-install-test.ps1 -Installer <新版安装包.exe> -Report <结果.json>
# 不需要旧版安装包：按旧版 0.3.x 的真实安装布局模拟一个「正在运行的旧版」（旧安装目录、旧本机服务进程占着端口、旧卸载登记、旧数据目录）。
param([Parameter(Mandatory=$true)][string]$Installer, [string]$Report = "win-install.json")
$ErrorActionPreference = "Stop"
$results = New-Object System.Collections.ArrayList
$failed = 0
function Check($ok, $name, $detail = "") {
  if ($ok) { Write-Host "✓ $name $detail" } else { Write-Host "✗ $name $detail"; $script:failed++ }
  [void]$results.Add(@{ pass = [bool]$ok; name = $name; detail = "$detail" })
}
$Product = "在案非诉工作台"
# 主程序文件名随 Cargo 包名，不是产品显示名；安装目录仍是纯英文 ZaiAnDesktop
$ProductExe = "zaian-desktop.exe"
$ProductExeAlt = "在案非诉工作台.exe"  # 兼容旧包若曾改名
$ExpectVersion = "0.51.0"
$InstDir = Join-Path $env:LOCALAPPDATA "ZaiAnDesktop"
$OldData = Join-Path $env:APPDATA "com.weilaibite.zaian.feisu"
$NewData = Join-Path $env:APPDATA "com.weilaibite.zaian.workbench"
$UninstKey = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\$Product"
$node = (Get-Command node).Source

function PortOpen($p) { try { $c = New-Object Net.Sockets.TcpClient; $c.Connect("127.0.0.1", $p); $c.Close(); return $true } catch { return $false } }
function NodeUnder($dir) { @(Get-CimInstance Win32_Process -Filter "Name='node.exe'" | Where-Object { $_.ExecutablePath -and $_.ExecutablePath.StartsWith($dir, [StringComparison]::OrdinalIgnoreCase) }) }
function AppProcs { @(Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -eq "zaian-desktop" -or $_.ProcessName -eq $Product }) }
function ResolveAppExe([string]$dir = $null) {
  $roots = @()
  if ($dir) { $roots += $dir }
  $roots += @($InstDir, $script:Custom)
  foreach ($root in $roots) {
    if (-not $root) { continue }
    foreach ($n in @($ProductExe, $ProductExeAlt)) {
      $p = Join-Path $root $n
      if (Test-Path $p) { return $p }
    }
  }
  return (Join-Path $InstDir $ProductExe)
}
function ActualInstDir {
  $exe = ResolveAppExe
  return (Split-Path -Parent $exe)
}

function DumpServerLog($tag) {
  $logDirs = @(
    (Join-Path $env:APPDATA "com.weilaibite.zaian.workbench"),
    (Join-Path $env:APPDATA "com.weilaibite.zaian.feisu"),
    (Join-Path $env:LOCALAPPDATA "com.weilaibite.zaian.workbench")
  )
  foreach ($d in $logDirs) {
    $lp = Join-Path $d "server.log"
    Write-Host "DIAG $tag look $lp exists=$(Test-Path $lp)"
    if (Test-Path $lp) {
      Write-Host "DIAG $tag server.log tail:"
      Get-Content $lp -Tail 80 -ErrorAction SilentlyContinue | ForEach-Object { Write-Host "LOG $_" }
      $dest = Join-Path (Split-Path $Report -Parent) ("server-log-" + $tag + ".txt")
      try { Copy-Item $lp $dest -Force; Write-Host "DIAG $tag copied to $dest" } catch { Write-Host "DIAG $tag copy fail $_" }
    }
  }
  Get-Process -ErrorAction SilentlyContinue | Where-Object { $_.ProcessName -match "zaian|node" } | ForEach-Object { Write-Host "DIAG proc $($_.ProcessName) pid=$($_.Id)" }
}

function Health($sec) {
  $t0 = Get-Date
  while (((Get-Date) - $t0).TotalSeconds -lt $sec) {
    foreach ($p in 18787..18887) {
      try { $r = Invoke-WebRequest -UseBasicParsing -TimeoutSec 2 "http://127.0.0.1:$p/api/setup/status"; if ($r.StatusCode -eq 200) { return @{ port = $p; body = $r.Content } } } catch {}
    }
    Start-Sleep -Seconds 2
  }
  return $null
}

# ---------- 1. 模拟正在运行的旧版 ----------
New-Item -ItemType Directory -Force -Path "$InstDir\sidecar" | Out-Null
Copy-Item $node "$InstDir\sidecar\node.exe"
Set-Content -Encoding UTF8 "$InstDir\sidecar\old-server.js" "require('http').createServer((q,s)=>s.end('old')).listen(18787,'127.0.0.1')"
Set-Content -Encoding UTF8 "$InstDir\sidecar\server.mjs" "// 0.3.8 旧版本机服务（模拟）"
$old = Start-Process -PassThru -WindowStyle Hidden -FilePath "$InstDir\sidecar\node.exe" -ArgumentList "`"$InstDir\sidecar\old-server.js`""
Start-Sleep -Seconds 2
New-Item -ItemType Directory -Force -Path $OldData | Out-Null
Set-Content -Encoding UTF8 (Join-Path $OldData "zaian.db") "旧版数据（模拟）"
New-Item -Force -Path $UninstKey | Out-Null
Set-ItemProperty $UninstKey -Name DisplayName -Value $Product
Set-ItemProperty $UninstKey -Name DisplayVersion -Value "0.3.8"
Set-ItemProperty $UninstKey -Name UninstallString -Value "`"$InstDir\uninstall.exe`""
# 另一份旧版装在用户自选目录（含中文和空格），卸载登记里记着它的位置
$Custom = Join-Path $env:LOCALAPPDATA "旧版 自选目录"
New-Item -ItemType Directory -Force -Path "$Custom\sidecar" | Out-Null
Copy-Item $node "$Custom\sidecar\node.exe"
Set-Content -Encoding UTF8 "$Custom\sidecar\old-server.js" "require('http').createServer((q,s)=>s.end('old')).listen(18788,'127.0.0.1')"
$old2 = Start-Process -PassThru -WindowStyle Hidden -FilePath "$Custom\sidecar\node.exe" -ArgumentList "`"$Custom\sidecar\old-server.js`""
Set-ItemProperty $UninstKey -Name InstallLocation -Value $Custom
Start-Sleep -Seconds 2
Check ((PortOpen 18787) -and (PortOpen 18788)) "模拟旧版：两处旧本机服务分别占用 18787、18788 端口"

# ---------- 2. 安装新版（静默） ----------
$p = Start-Process -PassThru -Wait -FilePath $Installer -ArgumentList "/S"
Check ($p.ExitCode -eq 0) "新版安装完成" "退出码 $($p.ExitCode)"
Start-Sleep -Seconds 3
Check ((NodeUnder $InstDir).Count -eq 0 -and $old.HasExited) "安装时结束了旧版本机服务进程（无残留进程）"
Check ($old2.HasExited -and (NodeUnder $Custom).Count -eq 0 -and -not (Test-Path "$Custom\sidecar")) "装在自选目录的旧版本机服务也被结束并清除"
Check (-not (PortOpen 18787) -and -not (PortOpen 18788)) "旧版占用的端口已释放"
$Act = ActualInstDir
$Act = ActualInstDir
$sidecar = Join-Path $Act "sidecar"
$oldJs = Join-Path $sidecar "old-server.js"
$srv = Join-Path $sidecar "server.mjs"
$condNoOld = -not (Test-Path $oldJs)
$condHasSrv = Test-Path $srv
$srvRaw = if ($condHasSrv) { Get-Content $srv -Raw -ErrorAction SilentlyContinue } else { "" }
$condNo038 = $condHasSrv -and -not ($srvRaw -match "0.3.8")
$srvSize = if ($condHasSrv) { (Get-Item $srv).Length } else { 0 }
$srvHead = if ($condHasSrv -and $srvSize -gt 0) { ($srvRaw.Substring(0, [Math]::Min(80, $srvRaw.Length)) -replace "[\r\n]"," ") } else { "" }
$sidecarCount = if (Test-Path $sidecar) { @(Get-ChildItem $sidecar -Force -ErrorAction SilentlyContinue).Count } else { -1 }
Write-Host "DIAG item1 Act=$Act"
Write-Host "DIAG item1 condNoOld=$condNoOld path=$oldJs"
Write-Host "DIAG item1 condHasSrv=$condHasSrv size=$srvSize"
Write-Host "DIAG item1 condNo038=$condNo038 head=$srvHead"
Write-Host "DIAG item1 sidecarFileCount=$sidecarCount"
Check $condNoOld "DIAG: old-server.js 已清除" "$oldJs"
Check $condHasSrv "DIAG: server.mjs 存在" "$srv size=$srvSize"
Check $condNo038 "DIAG: server.mjs 不含 0.3.8" "head=$srvHead"
Check ($condNoOld -and $condHasSrv -and $condNo038) "旧版本机服务文件已全部清除，换成新版文件" "noOld=$condNoOld hasSrv=$condHasSrv no038=$condNo038 | $Act"
# 有自选目录登记时，产品保持装在自选目录；否则装在 ZaiAnDesktop
$Act = ActualInstDir
$exeOk = Test-Path (ResolveAppExe)
$englishDefault = ($Act -eq $InstDir)
Check $exeOk "程序已安装且能定位主程序" (ResolveAppExe)
Check (($Act -eq $Custom) -or $englishDefault) "安装目录遵循卸载登记/默认英文路径" "$Act"
$ver = (Get-ItemProperty $UninstKey -ErrorAction SilentlyContinue).DisplayVersion
Check ($ver -eq $ExpectVersion) "「应用和功能」里只登记新版 $ExpectVersion" "$ver"
Check (-not (Test-Path (Join-Path $InstDir "sidecar\model-defaults.dat"))) "安装目录里没有任何内置模型配置文件"
$keyHits = @(Get-ChildItem -Recurse -File "$InstDir\sidecar" -Include *.mjs,*.json,*.txt,*.dat -ErrorAction SilentlyContinue | Where-Object { $_.Length -lt 30MB } | Select-String -Pattern "sk-[A-Za-z0-9]{20,}" -List)
Check ($keyHits.Count -eq 0) "安装目录里没有任何模型密钥"

# ---------- 3. 首次启动：用新数据目录，不读旧数据 ----------
$Act = ActualInstDir; $app = Start-Process -PassThru -FilePath (ResolveAppExe $Act)
$h = Health 120
if ($null -eq $h) { DumpServerLog "first-start" }
Check ($null -ne $h) "首次启动本机服务正常" $(if ($h) { "端口 $($h.port)" } else { "Health null; see DIAG server.log" })
Check ($h -and $h.body -match '"needsSetup":true') "首次启动进入「建立账户」，不带旧版账户" $(if ($h) { $h.body } else { "" })
Check ((Test-Path $NewData) -and (Test-Path (Join-Path $NewData "zaian.db"))) "新版使用新的数据目录 com.weilaibite.zaian.workbench"
Check ((Get-Content (Join-Path $OldData "zaian.db") -Raw) -match "旧版数据") "旧版数据目录未被读取或改写"

# ---------- 4. 运行中再次安装（升级/修复） ----------
$p2 = Start-Process -PassThru -Wait -FilePath $Installer -ArgumentList "/S"
Start-Sleep -Seconds 3
Check ($p2.ExitCode -eq 0) "程序运行中覆盖安装成功（不因文件占用失败）" "退出码 $($p2.ExitCode)"
Check ((AppProcs).Count -eq 0 -and (NodeUnder $InstDir).Count -eq 0) "覆盖安装时结束了正在运行的程序和本机服务"
Check (Test-Path (Join-Path $NewData "zaian.db")) "覆盖安装保留新版的数据"
$app2 = Start-Process -PassThru -FilePath (ResolveAppExe)
$h2 = Health 120
Check ($null -ne $h2) "覆盖安装后可以正常启动"

# ---------- 5. 卸载 ----------
$Act = ActualInstDir; $un = Join-Path $Act "uninstall.exe"
$p3 = Start-Process -PassThru -Wait -FilePath $un -ArgumentList "/S"
Start-Sleep -Seconds 5
Check ((AppProcs).Count -eq 0 -and (NodeUnder $InstDir).Count -eq 0) "卸载时结束程序和本机服务，无残留进程"
Check (-not (Test-Path "$Act\sidecar")) "卸载后本机服务目录已删除" "$Act"
Check (-not (Test-Path $UninstKey)) "卸载后「应用和功能」里不再登记"
$free = $true; foreach ($pp in 18787..18790) { if (PortOpen $pp) { $free = $false } }
Check $free "卸载后不占用本软件端口"

$fin = @{ platform = "windows"; results = $results; failed = $failed }
$fin | ConvertTo-Json -Depth 5 | Set-Content -Encoding UTF8 $Report
Write-Host "`n安装验收：$($results.Count - $failed) 项通过，$failed 项未通过"
exit $failed
