# Startet alle Test-Harnesses gegen das Addon. Aufruf aus dem Repo-Root:
#   powershell -ExecutionPolicy Bypass -File dev\tests\run_tests.ps1
#   $env:LUA = "C:\Pfad\lua.exe"   (optional, sonst wird lua / lua5.1 / lua54 im PATH gesucht)
$here  = Split-Path -Parent $MyInvocation.MyCommand.Path
$addon = (Resolve-Path (Join-Path $here "..\..\GoldFlip")).Path
$lua = $env:LUA
if (-not $lua) {
  foreach ($c in "lua", "lua5.1", "lua54", "lua53", "texlua") {
    $cmd = Get-Command $c -ErrorAction SilentlyContinue
    if ($cmd) { $lua = $cmd.Source; break }
  }
}
if (-not $lua) { Write-Host "Kein Lua gefunden. Z. B. installieren mit: winget install DEVCOM.Lua"; exit 2 }
$names = @("harness3b") + (4..72 | ForEach-Object { "harness$_" })
$fail = 0
Push-Location $here
foreach ($n in $names) {
  $out = & $lua (Join-Path $here "$n.lua") $addon $here 2>&1
  if ($LASTEXITCODE -eq 0) { Write-Host "OK     $n" }
  else { Write-Host "FEHLER $n" -ForegroundColor Red; $out | Select-Object -Last 5 | ForEach-Object { Write-Host "       $_" }; $fail++ }
}
Pop-Location
if ($fail -eq 0) { Write-Host "`nAlle Tests bestanden." } else { Write-Host "`n$fail Harness(es) fehlgeschlagen." }
exit $fail
