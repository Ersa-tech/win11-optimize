# Parse every PowerShell file in the repo and fail on syntax errors.
# Also validates JSON config files. Safe to run on Windows or on Linux with pwsh.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $root) { $root = Get-Location }

$failed = 0
$psFiles = Get-ChildItem -LiteralPath $root -Recurse -Filter '*.ps1' | Where-Object { $_.FullName -notmatch '\\\.git\\' }
foreach ($file in $psFiles) {
    $tokens = $null
    $errors = $null
    [void][System.Management.Automation.Language.Parser]::ParseFile($file.FullName, [ref]$tokens, [ref]$errors)
    if ($errors -and $errors.Count -gt 0) {
        foreach ($e in $errors) {
            Write-Host ("PARSE FAIL {0}:{1} {2}" -f $file.FullName, $e.Extent.StartLineNumber, $e.Message)
        }
        $failed += $errors.Count
    } else {
        Write-Host ("PARSE OK  {0}" -f $file.FullName)
    }
}

$jsonFiles = Get-ChildItem -LiteralPath (Join-Path $root 'config') -Filter '*.json'
foreach ($file in $jsonFiles) {
    try {
        $null = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
        Write-Host ("JSON OK   {0}" -f $file.FullName)
    } catch {
        Write-Host ("JSON FAIL {0}: {1}" -f $file.FullName, $_.Exception.Message)
        $failed++
    }
}

if ($failed -gt 0) {
    Write-Host "Validation failed: $failed error(s)"
    exit 1
}
Write-Host "Validation passed: $($psFiles.Count) scripts, $($jsonFiles.Count) config files."
exit 0
