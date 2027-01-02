param([Parameter(Mandatory)][ValidateSet('Driver','Handoff','BeforeInstall','Launch')] [string] $Stage)
$ErrorActionPreference = 'Stop'
if ($env:GITHUB_ACTIONS -ne 'true' -or !$IsWindows) { throw 'Expected a hosted Windows job' }
if ($Stage -eq 'Driver') {
  $driver = Join-Path $env:RUNNER_TEMP 'puer-driver'
  New-Item -ItemType Directory -Path $driver | Out-Null
  Copy-Item -LiteralPath '..\.github\browser\package.json', '..\.github\browser\package-lock.json' -Destination $driver
  npm ci --prefix $driver --no-audit --no-fund --ignore-scripts
  if ($LASTEXITCODE -ne 0) { throw 'Browser driver installation failed' }
  "NODE_PATH=$(Join-Path $driver 'node_modules')" >> $env:GITHUB_ENV
  return
}
if ($Stage -eq 'Launch') {
  $target = Join-Path $env:RUNNER_TEMP 'PuerInstall'
  $exe = Get-Item -LiteralPath (Join-Path $target '普尔查.exe')
  if ($exe.PSIsContainer -or $exe.LinkType -or (Get-Item -LiteralPath $target).LinkType) { throw 'Unexpected application path' }
  $app = Start-Process -FilePath $exe.FullName -PassThru
  for ($i = 0; $i -lt 60; $i++) {
    Start-Sleep -Milliseconds 500
    $app.Refresh()
    if ($app.HasExited) { throw "Early exit $($app.ExitCode)" }
    if ($app.MainWindowHandle -ne 0 -and $app.MainWindowTitle -like '*普尔查*' -and $app.Responding) { break }
  }
  Start-Sleep -Seconds 4
  $app.Refresh()
  if ($app.HasExited -or $app.MainWindowHandle -eq 0 -or !$app.Responding -or $app.MainWindowTitle -notlike '*普尔查*') { throw 'No responsive desktop window' }
  Write-Output "PASS normal startup and responsive window $($app.MainWindowTitle)"
  if (!$app.CloseMainWindow() -or !$app.WaitForExit(20000) -or $app.ExitCode -ne 0) { throw 'Normal close failed' }
  Write-Output "PASS normal exit, Windows $([System.Environment]::OSVersion.Version)"
  return
}
if ($env:EXPECTED -cnotmatch '^[a-f0-9]{64}$') { throw 'Invalid checksum' }
$file = Get-Item -LiteralPath 'dist/Puer-0.6.8-Windows-x64.exe'
if ($file.LinkType -or $file.PSIsContainer -or (Get-Item -LiteralPath 'dist').LinkType) { throw 'Unexpected installer path' }
$hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
if ($hash -ne $env:EXPECTED) { throw 'Unexpected installation input' }
if ($Stage -eq 'Handoff') {
  $marked = Get-Item -LiteralPath $file.FullName -Stream Zone.Identifier -ErrorAction SilentlyContinue
  Write-Output "Verified browser file for handoff. Internet zone metadata present: $([bool]$marked)"
  return
}
Write-Output "PASS SHA256 after handoff $hash"
