# Exports the MRCS 2.0 machine parts: printable STLs (print orientation), viewer STLs, and machine.json (key numbers).
$ErrorActionPreference = "Continue"
$scad = "C:\Program Files\OpenSCAD\openscad.com"
$root = Split-Path -Parent $PSScriptRoot
$model = Join-Path $root "machine\mrcs2_machine.scad"
$outDir = Join-Path $root "stl\machine"
$log = Join-Path $outDir "export_log.txt"
New-Item -ItemType Directory -Force (Join-Path $outDir "print"), (Join-Path $outDir "view") | Out-Null
"start $(Get-Date)" | Out-File $log

function Run-Scad($out, $partName) {
  # Windows PowerShell drops bare inner quotes when calling an exe, so pass them as \"
  Start-Process -FilePath $scad -ArgumentList @("-o", "`"$out`"", "-D", "part=\`"$partName\`"", "`"$model`"") `
    -NoNewWindow -Wait -RedirectStandardError (Join-Path $outDir "last_openscad.txt")
}

$echo = Join-Path $outDir "info.echo"
Run-Scad $echo "info"
$line = Get-Content $echo | Where-Object { $_ -match '^ECHO: "' } | Select-Object -First 1
if ($line) {
  $json = $line -replace '^ECHO: "', '' -replace '"$', '' -replace '\\"', '"'
  $json | Out-File -Encoding ascii (Join-Path $outDir "machine.json")
  "info   machine.json OK" | Out-File -Append $log
} else { "info   machine.json FAILED" | Out-File -Append $log }
Remove-Item $echo -ErrorAction SilentlyContinue

$jobs = @(
  @("print", "fit_test"), @("print", "servo_drive"), @("print", "servo_bracket"), @("print", "bracket_stop"), @("print", "lock_wedge"),
  @("print", "motor_cradle"), @("print", "base_ring"), @("print", "top_post"), @("print", "top_plate"), @("print", "control_console"),
  @("print", "drive_spacer"), @("print", "cube_attachment"),
  @("view", "v_servo"), @("view", "v_nema"), @("view", "v_drive"), @("view", "v_drive_cut"), @("view", "v_attachment"),
  @("view", "v_bracket"), @("view", "v_stop"), @("view", "v_wedge"), @("view", "v_cradle"), @("view", "v_ring"), @("view", "v_posts"),
  @("view", "v_plate"), @("view", "v_console"), @("view", "v_spacers")
)
Get-ChildItem (Join-Path $outDir "print"), (Join-Path $outDir "view") -Filter *.stl | Remove-Item
foreach ($j in $jobs) {
  $out = Join-Path $outDir ($j[0] + "\" + $j[1] + ".stl")
  $t0 = Get-Date
  Run-Scad $out $j[1]
  $ok = (Test-Path $out) -and ((Get-Item $out).Length -gt 1000)
  "{0,-6} {1,-16} {2,6:N0} s  {3}" -f $j[0], $j[1], ((Get-Date) - $t0).TotalSeconds, $(if ($ok) { "OK" } else { "FAILED" }) | Out-File -Append $log
}
# the other two shaft fits (fit_test tells you which one to print)
foreach ($n in 1, 3) {
  $out = Join-Path $outDir "print\servo_drive_fit$n.stl"
  Start-Process -FilePath $scad -ArgumentList @("-o", "`"$out`"", "-D", "part=\`"servo_drive\`"", "-D", "drive_fit=$n", "`"$model`"") `
    -NoNewWindow -Wait -RedirectStandardError (Join-Path $outDir "last_openscad.txt")
}
"done $(Get-Date)" | Out-File -Append $log
