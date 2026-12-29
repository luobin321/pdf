$ErrorActionPreference = 'SilentlyContinue'
$cands = New-Object System.Collections.Generic.List[string]
if ($env:PDF_SKILL_PYTHON) { $cands.Add($env:PDF_SKILL_PYTHON) }
foreach ($c in (Get-Command python.exe -All -ErrorAction SilentlyContinue)) {
    if ($c.Source -and $c.Source -notmatch 'WindowsApps') { $cands.Add($c.Source) }
}
foreach ($ver in 'Python314','Python313','Python312','Python311','Python310') {
    $cands.Add((Join-Path $env:LOCALAPPDATA "Programs\Python\$ver\python.exe"))
}
$d = Join-Path $env:LOCALAPPDATA 'Doubao\User Data\sandbox_runtime\bases'
if (Test-Path -LiteralPath $d) {
    foreach ($g in (Get-ChildItem -LiteralPath $d -Directory)) {
        $cands.Add((Join-Path $g.FullName 'python\python.exe'))
    }
}
foreach ($c in $cands) {
    if (-not (Test-Path -LiteralPath $c)) { continue }
    & $c -c "import pymupdf" 2>$null | Out-Null
    if ($LASTEXITCODE -eq 0) { Write-Output $c; exit 0 }
}
exit 1
