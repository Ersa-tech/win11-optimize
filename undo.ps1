#Requires -Version 5.1
<#
.SYNOPSIS
    Reverses policies, IFEO, services, tasks, DNS, and the Edge reinstall block where that is safe.
.DESCRIPTION
    Does not reinstall removed Appx packages, Edge, OneDrive, or winget apps.
    Does not re-enable telemetry beyond deleting the policy values and re-enabling tasks/services.
#>
[CmdletBinding(SupportsShouldProcess = $true)]
param(
    [switch]$Policies,
    [switch]$Ifeo,
    [switch]$Services,
    [switch]$Tasks,
    [switch]$Network,
    [switch]$Performance,
    [switch]$Chrome,
    [switch]$EdgeBlock,
    [switch]$All,
    [string]$ConfigDir,
    [string]$LogPath
)

$ErrorActionPreference = 'Continue'
$script:Root = $PSScriptRoot
if (-not $ConfigDir) { $ConfigDir = Join-Path $script:Root 'config' }
if (-not $LogPath) { $LogPath = Join-Path $env:PUBLIC 'win-setup-script.log' }
$script:ConfigDir = $ConfigDir
$script:LogPath = $LogPath

function Test-SetupIsAdmin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

if (-not (Test-SetupIsAdmin)) {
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
    if ($WhatIfPreference -eq [System.Management.Automation.ActionPreference]::Continue) { $argList += '-WhatIf' }
    $self = Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
    $p = Start-Process -FilePath $self -ArgumentList $argList -Verb RunAs -PassThru -Wait
    exit $p.ExitCode
}

. (Join-Path $script:Root 'modules\Common.ps1')
. (Join-Path $script:Root 'modules\Apps.ps1')
. (Join-Path $script:Root 'modules\Chrome.ps1')
. (Join-Path $script:Root 'modules\Network.ps1')
. (Join-Path $script:Root 'modules\Performance.ps1')
. (Join-Path $script:Root 'modules\RemoveEdge.ps1')

$any = $Policies -or $Ifeo -or $Services -or $Tasks -or $Network -or $Performance -or $Chrome -or $EdgeBlock
if ($All -or -not $any) {
    $Policies = $true
    $Ifeo = $true
    $Services = $true
    $Tasks = $true
    $Network = $true
    $Performance = $true
    $Chrome = $true
    $EdgeBlock = $true
}

Write-SetupLog "=== win-setup-script undo start (WhatIf=$(Test-SetupWhatIf)) ==="

if ($Chrome) { Invoke-WinSetupUndoChrome }

if ($Policies) {
    Write-SetupLog 'Removing policy values (Copilot, Recall, Widgets, Spotlight, ads, activity history, Edge background, advertising)...'
    $policyValues = @(
        @('HKCU:\Software\Policies\Microsoft\Windows\Explorer', 'DisableSearchBoxSuggestions'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Dsh', 'AllowNewsAndInterests'),
        @('HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot', 'TurnOffWindowsCopilot'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot', 'TurnOffWindowsCopilot'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI', 'DisableAIDataAnalysis'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI', 'AllowRecallEnablement'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI', 'DisableClickToDo'),
        @('HKCU:\Software\Policies\Microsoft\Windows\WindowsAI', 'DisableAIDataAnalysis'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Edge', 'StartupBoostEnabled'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Edge', 'BackgroundModeEnabled'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Edge', 'HubsSidebarEnabled'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent', 'DisableWindowsConsumerFeatures'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent', 'DisableConsumerAccountStateContent'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent', 'DisableSoftLanding'),
        @('HKCU:\Software\Policies\Microsoft\Windows\CloudContent', 'DisableWindowsSpotlightFeatures'),
        @('HKCU:\Software\Policies\Microsoft\Windows\CloudContent', 'DisableTailoredExperiencesWithDiagnosticData'),
        @('HKCU:\Software\Policies\Microsoft\Windows\CloudContent', 'DisableThirdPartySuggestions'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\System', 'EnableActivityFeed'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\System', 'PublishUserActivities'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\System', 'UploadUserActivities'),
        @('HKLM:\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo', 'DisabledByGroupPolicy'),
        @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection', 'AllowTelemetry'),
        @('HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection', 'MaxTelemetryAllowed')
    )
    foreach ($item in $policyValues) {
        Remove-SetupRegistryValue -Path $item[0] -Name $item[1]
    }
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' -Name 'Value' -Value 'Allow' -Type String
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' -Name 'Value' -Value 'Allow' -Type String
}

if ($Ifeo) { Invoke-WinSetupUndoIfeo }

if ($Services) {
    $cfg = Get-SetupConfig -Name 'services-tasks'
    foreach ($s in $cfg.disableServices) {
        $startup = 'Manual'
        if ($s -eq 'Spooler') { $startup = 'Automatic' }
        Set-SetupServiceStartup -Name $s -StartupType $startup
    }
    Set-SetupServiceStartup -Name 'SysMain' -StartupType Automatic
    foreach ($s in $cfg.manualServices) {
        Set-SetupServiceStartup -Name $s -StartupType Manual
    }
    Set-SetupServiceStartup -Name 'WSearch' -StartupType Automatic
    Write-SetupLog 'Services restored to conservative defaults (Spooler Automatic, SysMain Automatic, previously-disabled services Manual). Adjust in services.msc if needed.'
}

if ($Tasks) {
    $cfg = Get-SetupConfig -Name 'services-tasks'
    foreach ($t in $cfg.disableTasks) {
        Enable-SetupScheduledTask -TaskPath $t.path -TaskName $t.name
    }
    Write-SetupLog 'Named telemetry tasks re-enabled. SoftLanding / NVIDIA / Office leftover tasks were not auto-enabled; turn those back on in Task Scheduler if you want them.'
}

if ($Network) { Invoke-WinSetupUndoNetwork }
if ($Performance) { Invoke-WinSetupUndoPerformance }
if ($EdgeBlock) { Invoke-WinSetupUndoRemoveEdge }

Write-SetupLog '=== win-setup-script undo done ==='
Write-Host ''
Write-Host 'Undo finished for reversible policy/IFEO/service/task/DNS items.' -ForegroundColor Green
Write-Host 'Removed apps (including Edge and Appx packages) are not reinstalled automatically.' -ForegroundColor Yellow
