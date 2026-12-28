$ErrorActionPreference = 'Stop'
$installer = Get-Item -LiteralPath 'dist/Wudengcha-0.5.2-Windows-x64.exe'
$target = Join-Path $env:RUNNER_TEMP 'WudengchaInstall'
if (Test-Path $target) { throw 'Test installation directory already exists' }
function Invoke-DesktopCheck([string] $Executable, [string] $Parameters, [int] $Seconds) {
  Write-Host "Launching $(Split-Path $Executable -Leaf) for verification"
  $child = Start-Process -FilePath $Executable -ArgumentList $Parameters -PassThru
  Write-Host "Process started with ID $($child.Id)"
  if (-not $child.WaitForExit(1000 * $Seconds)) { throw 'Timed out waiting for the installer or UI verification' }
  if ($child.ExitCode -ne 0) { throw "Application check exited with $($child.ExitCode)" }
  Write-Host "Process exited successfully"
  return $child.Id
}
if ($env:PUER_FROM_051 -eq '1') {
  $old = Join-Path $env:RUNNER_TEMP 'Wudengcha-0.5.1-Windows-x64.exe'
  Invoke-WebRequest -Uri 'https://github.com/shengbomax/wudengcha/releases/download/0.5.1/Wudengcha-0.5.1-Windows-x64.exe' -OutFile $old -MaximumRetryCount 3 -RetryIntervalSec 4
  if ((Get-FileHash -LiteralPath $old -Algorithm SHA256).Hash -ne '0ae661901b068342b14f43a8432281a0a79cd810fb8418232ed490588d32a1c6') { throw 'Wrong 0.5.1 installer' }
  $null = Invoke-DesktopCheck $old "/S /currentuser /D=$target" 180
  if (-not (Test-Path -LiteralPath (Join-Path $target '雾灯查.exe'))) { throw 'Missing previous executable' }
  Write-Host 'PASS previously published 0.5.1 installed'
}
$null = Invoke-DesktopCheck $installer.FullName "/S /currentuser /D=$target" 180
$programs = @(Get-ChildItem -LiteralPath $target -File -Filter '*.exe' | Where-Object { $_.Name -notmatch '^Uninstall' })
if ($programs.Count -ne 1) { throw 'Expected exactly one installed application' }
$binary = $programs[0]
if ($binary.Name -ne '普尔查.exe') { throw 'Expected the new application name' }
if ($env:PUER_FROM_051 -eq '1') { Write-Host 'PASS in-place Windows upgrade 0.5.1 to 0.5.2' }
$bytes = [IO.File]::ReadAllBytes($binary.FullName)
$offset = [BitConverter]::ToInt32($bytes, 0x3c)
if ([BitConverter]::ToUInt16($bytes,$offset + 4) -ne 0x8664) { throw 'Installed app is not x64' }
$processID = Invoke-DesktopCheck $binary.FullName '--verify-ui' 100
$marker = Join-Path ([IO.Path]::GetTempPath()) "Wudengcha-verification-$processID.json"
$proof = Get-Content -LiteralPath $marker -Raw | ConvertFrom-Json
if ($proof.version -ne '0.5.2' -or $proof.arch -ne 'x64' -or $proof.platform -ne 'win32') { throw 'Wrong version or platform' }
foreach ($name in @('first-run','skip','keyword-only','multi-term','preview-intent','save-to-list','simulated-deepseek','report','update-intent','renderer-isolation','packaged-resources','five-default-sources','masked-preview','studio-isolation','project-save','selection-capture','report-anchors','project-reopen',
  'provider-icons','antigravity-login-guide','gemini-api-option','antigravity-recheck','simulated-antigravity','simulated-antigravity-report',
  'two-query-modes','phone-consent','ip-chain','private-report','private-revoke','privacy-local','privacy-mixed-row','privacy-dedup','privacy-file','privacy-revoke','privacy-project-isolation','scholar-offline',
  'privacy-comparison','owner-report','progressive-results','retry-source','connection-timeline','no-legacy-ip-request','process-counters')) {
  if ($name -notin $proof.checks) { throw "Missing test $name" }
  Write-Output "PASS installed $name"
}
$hash = (Get-FileHash -LiteralPath $installer.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Output "Verified installed Windows x64 $($proof.version)"
Write-Output "Windows package SHA256 $hash"
"hash=$hash" >> $env:GITHUB_OUTPUT
