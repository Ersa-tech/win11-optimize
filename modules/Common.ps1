# Shared helpers for win-setup-script. Dot-sourced from setup.ps1 / undo.ps1.
# Compatible with Windows PowerShell 5.1 and PowerShell 7.

Set-StrictMode -Version Latest

function Test-IsAdministrator {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = New-Object Security.Principal.WindowsPrincipal($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Write-SetupLog {
    param(
        [Parameter(Mandatory = $true)][string]$Message,
        [ValidateSet('INFO', 'WARN', 'ERROR', 'WHATIF')][string]$Level = 'INFO'
    )
    $ts = Get-Date -Format 'yyyy-MM-dd HH:mm:ss'
    $line = "$ts [$Level] $Message"
    Write-Host $line
    if ($script:LogPath) {
        try {
            $dir = Split-Path -Parent $script:LogPath
            if ($dir -and -not (Test-Path -LiteralPath $dir)) {
                New-Item -ItemType Directory -Path $dir -Force | Out-Null
            }
            Add-Content -LiteralPath $script:LogPath -Value $line -Encoding UTF8
        } catch {
            Write-Host "WARN: could not write log file: $($_.Exception.Message)"
        }
    }
}

function Test-SetupWhatIf {
    return ($WhatIfPreference -eq [System.Management.Automation.ActionPreference]::Continue)
}

function Get-SetupConfig {
    param([Parameter(Mandatory = $true)][string]$Name)
    $base = $script:ConfigDir
    if (-not $base) { $base = Join-Path $PSScriptRoot '..\config' }
    $path = Join-Path $base "$Name.json"
    if (-not (Test-Path -LiteralPath $path)) {
        throw "Config file not found: $path"
    }
    $raw = Get-Content -LiteralPath $path -Raw -Encoding UTF8
    return ($raw | ConvertFrom-Json)
}

function Set-SetupRegistry {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name,
        $Value,
        [ValidateSet('DWord', 'String', 'ExpandString', 'Binary', 'QWord')][string]$Type = 'DWord'
    )
    $display = "$Path\$Name=$Value"
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "set $display"
        return
    }
    try {
        if (-not (Test-Path -LiteralPath $Path)) {
            New-Item -Path $Path -Force | Out-Null
        }
        $existing = Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue
        if ($null -ne $existing) {
            $current = $existing.$Name
            $same = $false
            if ($Type -eq 'Binary' -and $current -is [byte[]] -and $Value -is [byte[]]) {
                $same = (($current -join ',') -eq ($Value -join ','))
            } else {
                $same = ("$current" -eq "$Value")
            }
            if ($same) {
                Write-SetupLog "already set $display"
                return
            }
        }
        New-ItemProperty -LiteralPath $Path -Name $Name -Value $Value -PropertyType $Type -Force -ErrorAction Stop | Out-Null
        Write-SetupLog "set $display"
    } catch {
        Write-SetupLog -Level ERROR -Message "FAIL reg $display : $($_.Exception.Message)"
    }
}

function Remove-SetupRegistryValue {
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Name
    )
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "remove $Path\$Name"
        return
    }
    try {
        if (Get-ItemProperty -LiteralPath $Path -Name $Name -ErrorAction SilentlyContinue) {
            Remove-ItemProperty -LiteralPath $Path -Name $Name -Force -ErrorAction Stop
            Write-SetupLog "removed $Path\$Name"
        }
    } catch {
        Write-SetupLog -Level ERROR -Message "FAIL remove $Path\$Name : $($_.Exception.Message)"
    }
}

function Get-WinGetPath {
    $cmd = Get-Command winget -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    $fallback = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\winget.exe'
    if (Test-Path -LiteralPath $fallback) { return $fallback }
    return $null
}

function Test-WinGetPackageInstalled {
    param([Parameter(Mandatory = $true)][string]$Id)
    $wg = Get-WinGetPath
    if (-not $wg) { return $false }
    & $wg list --id $Id -e --accept-source-agreements --disable-interactivity *> $null
    return ($LASTEXITCODE -eq 0)
}

function Install-WinGetPackage {
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [string]$Name = $Id,
        [int]$TimeoutSec = 900
    )
    $wg = Get-WinGetPath
    if (-not $wg) {
        Write-SetupLog -Level ERROR -Message "winget not found; skip $Name ($Id)"
        return $false
    }
    if (Test-WinGetPackageInstalled -Id $Id) {
        Write-SetupLog "$Name ($Id) already installed"
        return $true
    }
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "winget install $Id"
        return $true
    }
    Write-SetupLog "installing $Name ($Id)"
    $wgArgs = @(
        'install', '--id', $Id, '-e', '--source', 'winget',
        '--accept-package-agreements', '--accept-source-agreements',
        '--silent', '--disable-interactivity'
    )
    try {
        $p = Start-Process -FilePath $wg -ArgumentList $wgArgs -PassThru -WindowStyle Hidden
        if (-not $p.WaitForExit($TimeoutSec * 1000)) {
            Write-SetupLog -Level WARN -Message "$Id still running after $TimeoutSec s (left running)"
            return $false
        }
        $ok = ($p.ExitCode -eq 0)
        Write-SetupLog "$Id exit=$($p.ExitCode)"
        return $ok
    } catch {
        Write-SetupLog -Level ERROR -Message "FAIL install $Id : $($_.Exception.Message)"
        return $false
    }
}

function Uninstall-WinGetPackage {
    param(
        [Parameter(Mandatory = $true)][string]$Id,
        [string]$Name = $Id
    )
    $wg = Get-WinGetPath
    if (-not $wg) { return $false }
    if (-not (Test-WinGetPackageInstalled -Id $Id)) {
        Write-SetupLog "$Name ($Id) not installed"
        return $true
    }
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "winget uninstall $Id"
        return $true
    }
    Write-SetupLog "uninstalling $Name ($Id)"
    $wgArgs = @('uninstall', '--id', $Id, '-e', '--silent', '--accept-source-agreements', '--disable-interactivity')
    try {
        $p = Start-Process -FilePath $wg -ArgumentList $wgArgs -PassThru -WindowStyle Hidden -Wait
        Write-SetupLog "$Id uninstall exit=$($p.ExitCode)"
        return ($p.ExitCode -eq 0)
    } catch {
        Write-SetupLog -Level ERROR -Message "FAIL uninstall $Id : $($_.Exception.Message)"
        return $false
    }
}

function Test-AppxProtected {
    param([string]$Name, $NeverRemove)
    if (-not $NeverRemove) { return $false }
    foreach ($pat in $NeverRemove) {
        if ($Name -like $pat) { return $true }
    }
    return $false
}

function Remove-AppxAndProvisioned {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [string[]]$NeverRemove
    )
    if (Test-AppxProtected -Name $Name -NeverRemove $NeverRemove) {
        Write-SetupLog -Level WARN -Message "refusing to remove protected package pattern match: $Name"
        return
    }
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "remove Appx/provisioned $Name"
        return
    }
    try {
        $prov = Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue
        if ($prov) {
            $prov | Where-Object { $_.DisplayName -like $Name } | ForEach-Object {
                if (Test-AppxProtected -Name $_.DisplayName -NeverRemove $NeverRemove) { return }
                try {
                    Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction Stop | Out-Null
                    Write-SetupLog "deprovisioned $($_.DisplayName)"
                } catch {
                    Write-SetupLog -Level ERROR -Message "FAIL deprovision $($_.DisplayName): $($_.Exception.Message)"
                }
            }
        }
    } catch {
        Write-SetupLog -Level ERROR -Message "FAIL provisioned lookup $Name : $($_.Exception.Message)"
    }
    $pkgs = Get-AppxPackage -AllUsers -Name $Name -ErrorAction SilentlyContinue
    foreach ($pkg in $pkgs) {
        if (Test-AppxProtected -Name $pkg.Name -NeverRemove $NeverRemove) { continue }
        try {
            Remove-AppxPackage -Package $pkg.PackageFullName -AllUsers -ErrorAction Stop
            Write-SetupLog "removed (all users) $($pkg.Name)"
        } catch {
            try {
                Remove-AppxPackage -Package $pkg.PackageFullName -ErrorAction Stop
                Write-SetupLog "removed (current user) $($pkg.Name)"
            } catch {
                Write-SetupLog -Level ERROR -Message "FAIL remove $($pkg.Name): $($_.Exception.Message)"
            }
        }
    }
}

function Disable-SetupScheduledTask {
    param([string]$TaskPath, [string]$TaskName)
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "disable task $TaskPath$TaskName"
        return
    }
    $task = Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction SilentlyContinue
    if (-not $task) { return }
    if ($task.State -eq 'Disabled') {
        Write-SetupLog "task already disabled: $TaskPath$TaskName"
        return
    }
    try {
        Disable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop | Out-Null
        Write-SetupLog "task disabled: $TaskPath$TaskName"
    } catch {
        Write-SetupLog -Level ERROR -Message "FAIL task $TaskName : $($_.Exception.Message)"
    }
}

function Enable-SetupScheduledTask {
    param([string]$TaskPath, [string]$TaskName)
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "enable task $TaskPath$TaskName"
        return
    }
    $task = Get-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction SilentlyContinue
    if (-not $task) { return }
    try {
        Enable-ScheduledTask -TaskPath $TaskPath -TaskName $TaskName -ErrorAction Stop | Out-Null
        Write-SetupLog "task enabled: $TaskPath$TaskName"
    } catch {
        Write-SetupLog -Level ERROR -Message "FAIL enable task $TaskName : $($_.Exception.Message)"
    }
}

function Set-SetupServiceStartup {
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][ValidateSet('Disabled', 'Manual', 'Automatic', 'AutomaticDelayedStart')][string]$StartupType,
        [switch]$Stop,
        [switch]$Start
    )
    $svc = Get-Service -Name $Name -ErrorAction SilentlyContinue
    if (-not $svc) {
        Write-SetupLog "service $Name not present"
        return
    }
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "service $Name -> $StartupType"
        return
    }
    try {
        if ($StartupType -eq 'AutomaticDelayedStart') {
            try {
                Set-Service -Name $Name -StartupType AutomaticDelayedStart -ErrorAction Stop
            } catch {
                & sc.exe config $Name start= delayed-auto | Out-Null
            }
        } else {
            Set-Service -Name $Name -StartupType $StartupType -ErrorAction Stop
        }
        if ($Stop) { Stop-Service -Name $Name -Force -ErrorAction SilentlyContinue }
        if ($Start) { Start-Service -Name $Name -ErrorAction SilentlyContinue }
        Write-SetupLog "service $Name -> $StartupType"
    } catch {
        Write-SetupLog -Level ERROR -Message "FAIL service $Name : $($_.Exception.Message)"
    }
}

function Get-FirstExistingPath {
    param([string[]]$Candidates)
    foreach ($c in $Candidates) {
        if ($c -and (Test-Path -LiteralPath $c)) { return $c }
    }
    return $null
}

function Restart-SetupExplorer {
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "restart explorer"
        return
    }
    Stop-Process -Name explorer -Force -ErrorAction SilentlyContinue
    Start-Sleep -Seconds 3
    if (-not (Get-Process -Name explorer -ErrorAction SilentlyContinue)) {
        Start-Process explorer.exe
    }
}

function New-SetupRestorePoint {
    param([string]$Description = 'Before win-setup-script')
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "create restore point: $Description"
        return
    }
    try {
        Enable-ComputerRestore -Drive 'C:\' -ErrorAction SilentlyContinue
        Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\SystemRestore' -Name 'SystemRestorePointCreationFrequency' -Value 0
        Checkpoint-Computer -Description $Description -RestorePointType MODIFY_SETTINGS -ErrorAction Stop
        Write-SetupLog "restore point created: $Description"
    } catch {
        Write-SetupLog -Level WARN -Message "restore point skipped: $($_.Exception.Message)"
    }
}

function Resolve-WinSetupRoot {
    if ($script:Root) { return $script:Root }
    if ($PSScriptRoot) {
        $parent = Split-Path -Parent $PSScriptRoot
        if ((Split-Path -Leaf $PSScriptRoot) -eq 'modules') { return $parent }
        return $PSScriptRoot
    }
    return (Get-Location).Path
}
