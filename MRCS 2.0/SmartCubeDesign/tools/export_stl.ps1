# Exports every printable part (print orientation) and the in-place parts used by viewer.html.
$ErrorActionPreference = "Continue"
# openscad.com is the console build: it waits until the render is done (openscad.exe returns at once)
$scad = "C:\Program Files\OpenSCAD\openscad.com"
if (-not (Test-Path $scad)) { $scad = "C:\Program Files\OpenSCAD\openscad.exe" }
$root = Split-Path -Parent $PSScriptRoot
$model = Join-Path $root "smart_cube.scad"
$log = Join-Path $root "stl\export_log.txt"
New-Item -ItemType Directory -Force (Join-Path $root "stl\print"), (Join-Path $root "stl\view") | Out-Null
"start $(Get-Date)" | Out-File $log

$jobs = @(
  @("print", "centre"), @("print", "edge"), @("print", "corner"), @("print", "core_half_a"),
  @("print", "core_half_b"), @("print", "centre_cap"), @("print", "tile"), @("print", "test_base"), @("print", "holder_test"),
  @("view", "core_full"), @("view", "centre_raw"), @("view", "edge_raw"), @("view", "corner_raw")
)
foreach ($j in $jobs) {
  $out = Join-Path $root ("stl\" + $j[0] + "\" + $j[1] + ".stl")
  $t0 = Get-Date
  # Windows PowerShell drops bare inner quotes when calling an exe, so pass them as \"
  $p = Start-Process -FilePath $scad -ArgumentList @("-o", "`"$out`"", "-D", "part=\`"$($j[1])\`"", "`"$model`"") `
       -NoNewWindow -Wait -PassThru -RedirectStandardError (Join-Path $root "stl\last_openscad.txt")
  $ok = (Test-Path $out) -and ((Get-Item $out).Length -gt 1000)
  "{0,-6} {1,-12} {2,6:N0} s  {3}" -f $j[0], $j[1], ((Get-Date) - $t0).TotalSeconds, $(if ($ok) { "OK" } else { "FAILED" }) | Out-File -Append $log
}
"done $(Get-Date)" | Out-File -Append $log
