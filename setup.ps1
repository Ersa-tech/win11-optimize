#Requires -Version 5.1
<#
.SYNOPSIS
    Modular Windows 11 setup: debloat, privacy, apps, Chrome policies, network, and performance.
.DESCRIPTION
    Elevates itself, creates a restore point, then runs the selected modules.
    Safe to re-run (idempotent). Use -WhatIf for a dry run. Does not flash firmware.
.NOTES
    Review config\*.json before running. -RemoveEdge, -RemoveOneDrive, -VBCable,
    and -Updates are opt-in.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$Debloat,
    [switch]$Privacy,
    [switch]$Apps,
    [switch]$Chrome,
    [switch]$Network,
    [switch]$Performance,
    [switch]$RemoveEdge,
    [switch]$RemoveOneDrive,
    [switch]$VBCable,
    [switch]$Updates,
    [switch]$All,
    [switch]$SkipRestorePoint,
    [string]$ConfigDir,
    [string]$LogPath
)

$ErrorActionPreference = 'Continue'

$script:Root = $PSScriptRoot
if (-not $ConfigDir) { $ConfigDir = Join-Path $script:Root 'config' }
if (-not $LogPath) { $LogPath = Join-Path $env:PUBLIC 'win-setup-script.log' }
$script:ConfigDir = $ConfigDir
$script:LogPath = $LogPath
$script:RemoveOneDrive = [bool]$RemoveOneDrive

function Test-SetupIsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-SetupRelaunchArgs {
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath)
    foreach ($key in $PSBoundParameters.Keys) {
        $val = $PSBoundParameters[$key]
        if ($val -is [switch]) {
            if ($val) { $argList += "-$key" }
        } else {
            $argList += "-$key"
            $argList += [string]$val
        }
    }
    if ($WhatIfPreference -eq [System.Management.Automation.ActionPreference]::Continue) {
        if ($argList -notcontains '-WhatIf') { $argList += '-WhatIf' }
    }
    if ($VerbosePreference -eq [System.Management.Automation.ActionPreference]::Continue) {
        if ($argList -notcontains '-Verbose') { $argList += '-Verbose' }
    }
    return , $argList
}

if (-not (Test-SetupIsAdmin)) {
    $argList = Get-SetupRelaunchArgs
    Write-Host 'Re-launching elevated...'
    $self = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    if ($PSVersionTable.PSEdition -eq 'Core') {
        $cmd = Get-Command pwsh -ErrorAction SilentlyContinue
        if ($cmd) { $self = $cmd.Source }
    }
    try {
        $p = Start-Process -FilePath $self -ArgumentList $argList -Verb RunAs -PassThru -Wait
        exit $p.ExitCode
    } catch {
        Write-Error "Elevation was cancelled or failed: $($_.Exception.Message)"
        exit 1
    }
}

. (Join-Path $script:Root 'modules\Common.ps1')
$moduleFiles = @(
    'Debloat.ps1', 'Privacy.ps1', 'Apps.ps1', 'Chrome.ps1', 'Network.ps1',
    'Performance.ps1', 'RemoveEdge.ps1', 'Updates.ps1', 'VBCable.ps1'
)
foreach ($f in $moduleFiles) {
    . (Join-Path $script:Root "modules\$f")
}

$coreRequested = $Debloat -or $Privacy -or $Apps -or $Chrome -or $Network -or $Performance
$extraRequested = $RemoveEdge -or $RemoveOneDrive -or $VBCable -or $Updates
if ($All -or (-not $coreRequested -and -not $extraRequested)) {
    $Debloat = $true
    $Privacy = $true
    $Apps = $true
    $Chrome = $true
    $Network = $true
    $Performance = $true
}

Write-SetupLog "=== win-setup-script start (elevated=True, WhatIf=$(Test-SetupWhatIf)) ==="
Write-SetupLog "config=$($script:ConfigDir) log=$($script:LogPath)"

if (-not $SkipRestorePoint) {
    New-SetupRestorePoint -Description 'Before win-setup-script'
} else {
    Write-SetupLog 'restore point skipped by -SkipRestorePoint'
}

$ran = @()
if ($Debloat) { Invoke-WinSetupDebloat; $ran += 'Debloat' }
if ($Privacy) { Invoke-WinSetupPrivacy; $ran += 'Privacy' }
if ($Apps) { Invoke-WinSetupApps; $ran += 'Apps' }
if ($Chrome) { Invoke-WinSetupChrome; $ran += 'Chrome' }
if ($Network) { Invoke-WinSetupNetwork; $ran += 'Network' }
if ($Performance) { Invoke-WinSetupPerformance; $ran += 'Performance' }
if ($RemoveEdge) { Invoke-WinSetupRemoveEdge; $ran += 'RemoveEdge' }
if ($VBCable) { Invoke-WinSetupVBCable; $ran += 'VBCable' }
if ($Updates) { Invoke-WinSetupUpdates; $ran += 'Updates' }

if ($Debloat -or $Privacy -or $Apps -or $Performance -or $RemoveEdge) {
    Restart-SetupExplorer
}

$rb = $false
try {
    $rb = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
          (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
} catch {
    Write-SetupLog -Level WARN -Message "could not read reboot-pending flags: $($_.Exception.Message)"
}
Write-SetupLog ("modules run: " + ($ran -join ', '))
Write-SetupLog "reboot pending=$rb (HAGS and some drivers also need a reboot)"
Write-SetupLog '=== win-setup-script done ==='
Write-Host ''
Write-Host 'Finished. Review the log, then restart the PC when convenient.' -ForegroundColor Green
if ($ran -contains 'RemoveEdge') {
    Write-Host 'Edge was removed. WebView2 was kept. Chrome will show a managed-by-organization notice.' -ForegroundColor Yellow
}
