$ErrorActionPreference = 'Stop'
$arch = $env:PUER_ARCH
if ($arch -notin @('x64','ia32','arm64')) { throw 'Unexpected target CPU' }
$cpu = @{x64='x64';ia32='x86';arm64='arm64'}[$arch]
$machine = @{x64=0x8664;ia32=0x14c;arm64=0xaa64}[$arch]
$installer = Get-Item -LiteralPath "dist/Puer-0.6.3-Windows-$cpu.exe"
$target = Join-Path $env:RUNNER_TEMP 'PuerInstall'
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
if ($env:PUER_FROM_062 -eq '1') {
  $old = Join-Path $env:RUNNER_TEMP 'Wudengcha-0.6.2-Windows-x64.exe'
  Invoke-WebRequest -Uri 'https://github.com/shengbomax/wudengcha/releases/download/0.6.2/Wudengcha-0.6.2-Windows-x64.exe' -OutFile $old -MaximumRetryCount 3 -RetryIntervalSec 4
  if ((Get-FileHash -LiteralPath $old -Algorithm SHA256).Hash -ne 'e0895c47e9b71df0861d17878fc902fc8ad947bf188fe2b7004d39f96daa1e2d') { throw 'Wrong 0.6.2 installer' }
  $null = Invoke-DesktopCheck $old "/S /currentuser /D=$target" 180
  if (-not (Test-Path -LiteralPath (Join-Path $target '普尔查.exe'))) { throw 'Missing previous executable' }
  Write-Host 'PASS previously published 0.6.2 installed'
}
$null = Invoke-DesktopCheck $installer.FullName "/S /currentuser /D=$target" 180
$programs = @(Get-ChildItem -LiteralPath $target -File -Filter '*.exe' | Where-Object { $_.Name -notmatch '^Uninstall' })
if ($programs.Count -ne 1) { throw 'Expected exactly one installed application' }
$binary = $programs[0]
if ($binary.Name -ne '普尔查.exe') { throw 'Expected the new application name' }
if ($env:PUER_FROM_062 -eq '1') { Write-Host 'PASS in-place Windows upgrade 0.6.2 to 0.6.3' }
$bytes = [IO.File]::ReadAllBytes($binary.FullName)
$offset = [BitConverter]::ToInt32($bytes, 0x3c)
if ([BitConverter]::ToUInt16($bytes,$offset + 4) -ne $machine) { throw 'Installed CPU mismatch' }
$processID = Invoke-DesktopCheck $binary.FullName '--verify-ui' 100
$marker = Join-Path ([IO.Path]::GetTempPath()) "Wudengcha-verification-$processID.json"
$proof = Get-Content -LiteralPath $marker -Raw | ConvertFrom-Json
if ($proof.version -ne '0.6.3' -or $proof.arch -ne $arch -or $proof.platform -ne 'win32') { throw 'Wrong version or platform' }
foreach ($name in @('public-markup','first-run','skip','keyword-only','multi-term','preview-intent','save-to-list','simulated-deepseek','report','update-intent','renderer-isolation','packaged-resources','five-default-sources','masked-preview','studio-isolation','project-save','selection-capture','report-anchors','project-reopen',
  'provider-icons','antigravity-login-guide','gemini-api-option','antigravity-recheck','simulated-antigravity','simulated-antigravity-report',
  'two-query-modes','phone-consent','ip-chain','private-report','private-revoke','privacy-local','privacy-mixed-row','privacy-dedup','privacy-file','privacy-revoke','privacy-project-isolation','scholar-offline',
  'privacy-comparison','owner-report','progressive-results','retry-source','connection-timeline','no-legacy-ip-request','process-counters')) {
  if ($name -notin $proof.checks) { throw "Missing test $name" }
  Write-Output "PASS installed $name"
}
$accountPid = Invoke-DesktopCheck $binary.FullName '--verify-cloud-ui' 100
$accountProof = Get-Content -LiteralPath (Join-Path ([IO.Path]::GetTempPath()) "Puer-account-$accountPid.json") -Raw | ConvertFrom-Json
if ($accountProof.version -ne '0.6.3' -or $accountProof.arch -ne $arch -or $accountProof.platform -ne 'win32') { throw 'Account page version mismatch' }
foreach ($name in @('cloud-start','isolated-account','no-local-code','register','bilingual-account','guest-capabilities','guest-ipc','bilingual-home','no-guest-project','dpapi-roundtrip')) {
  if ($name -notin $accountProof.checks) { throw "Missing test $name" }
  Write-Output "PASS installed $name"
}
$hash = (Get-FileHash -LiteralPath $installer.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
Write-Output "Verified installed Windows $cpu $($proof.version)"
Write-Output "Windows package SHA256 $hash"
"hash=$hash" >> $env:GITHUB_OUTPUT

node tests/public-package.cjs
if ($LASTEXITCODE -ne 0) { throw 'Installed resources check failed' }
if ($env:GITHUB_ACTIONS -eq 'true' -and $env:PUER_VERIFY_UNINSTALL -eq '1') {
  # Only on the disposable hosted runner. Never operate on an existing profile.
  $profileDir = Join-Path $env:APPDATA 'PuerDesktop'
  if (Test-Path -LiteralPath $profileDir) { throw 'Refusing to modify a preexisting profile' }
  $loginDir = Join-Path $profileDir 'Login'
  $projectsDir = Join-Path $profileDir 'Projects'
  New-Item -ItemType Directory -Path $loginDir,$projectsDir -Force | Out-Null
  $testLogin = Join-Path $loginDir 'desktop.bin'
  $testProject = Join-Path $projectsDir 'preserve-me.txt'
  Set-Content -LiteralPath $testLogin -Value 'mock-dpapi-file'
  Set-Content -LiteralPath $testProject -Value 'local-only'
  $null = Invoke-DesktopCheck $installer.FullName "/S /currentuser /D=$target" 180
  if ((Get-Content -LiteralPath $testLogin -Raw).Trim() -ne 'mock-dpapi-file') { throw 'Reinstall erased the saved login' }
  Write-Output 'PASS Windows in-place reinstall preserves login'
  $uninstaller = @(Get-ChildItem -LiteralPath $target -File -Filter 'Uninstall*.exe')
  if ($uninstaller.Count -ne 1) { throw 'Expected a single Windows uninstaller' }
  $null = Invoke-DesktopCheck $uninstaller[0].FullName '/S /currentuser' 100
  for ($i = 0; $i -lt 60 -and ((Test-Path -LiteralPath $testLogin) -or (Test-Path -LiteralPath $binary.FullName)); $i++) {
    Start-Sleep -Seconds 1
  }
  if ((Test-Path -LiteralPath $testLogin) -or (Test-Path -LiteralPath $binary.FullName)) { throw 'Uninstall did not clear login and binary' }
  if ((Get-Content -LiteralPath $testProject -Raw).Trim() -ne 'local-only') { throw 'Uninstall touched local projects' }
  Write-Output 'PASS Windows uninstall forgets login and preserves local projects'
}
