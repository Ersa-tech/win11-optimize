function Invoke-WinSetupApps {
    Write-SetupLog '=== Apps start ==='
    $cfg = Get-SetupConfig -Name 'apps'
    $installed = @{}

    foreach ($app in $cfg.winget) {
        $timeout = 900
        if ($app.PSObject.Properties.Name -contains 'timeoutSec' -and $app.timeoutSec) {
            $timeout = [int]$app.timeoutSec
        }
        $ok = Install-WinGetPackage -Id $app.id -Name $app.name -TimeoutSec $timeout
        $installed[$app.id] = $ok
    }

    if ($cfg.removeChatGPTDesktop) {
        if (Test-SetupWhatIf) {
            Write-SetupLog -Level WHATIF -Message 'remove ChatGPT desktop (OpenAI.Codex)'
        } else {
            Get-Process -Name ChatGPT -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
            Get-AppxPackage -AllUsers -Name 'OpenAI.Codex' -ErrorAction SilentlyContinue | ForEach-Object {
                try {
                    Remove-AppxPackage -Package $_.PackageFullName -AllUsers -ErrorAction Stop
                    Write-SetupLog 'removed ChatGPT desktop (OpenAI.Codex)'
                } catch {
                    try {
                        Remove-AppxPackage -Package $_.PackageFullName -ErrorAction Stop
                        Write-SetupLog 'removed ChatGPT desktop (current user)'
                    } catch {
                        Write-SetupLog -Level ERROR -Message "FAIL remove ChatGPT: $($_.Exception.Message)"
                    }
                }
            }
        }
    }

    if ($cfg.shareXPrintScreenAndStartup) {
        Set-SetupRegistry -Path 'HKCU:\Control Panel\Keyboard' -Name 'PrintScreenKeyForSnippingEnabled' -Value 0
        $sx = Get-FirstExistingPath -Candidates @(
            (Join-Path $env:ProgramFiles 'ShareX\ShareX.exe'),
            (Join-Path ${env:ProgramFiles(x86)} 'ShareX\ShareX.exe')
        )
        if ($sx) {
            Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'ShareX' -Value ('"' + $sx + '" -silent') -Type String
        } else {
            Write-SetupLog 'ShareX exe not found; startup entry skipped'
        }
    }

    if ($cfg.everythingTrayStartup) {
        $ev = Get-FirstExistingPath -Candidates @(
            (Join-Path $env:ProgramFiles 'Everything\Everything.exe'),
            (Join-Path ${env:ProgramFiles(x86)} 'Everything\Everything.exe')
        )
        if ($ev) {
            Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' -Name 'Everything' -Value ('"' + $ev + '" -startup') -Type String
        } else {
            Write-SetupLog 'Everything exe not found; tray startup skipped'
        }
    }

    if ($cfg.replaceTaskManagerWithSystemInformer) {
        Set-SystemInformerIfeo -Enable
    }

    Disable-SetupAutoStart -Patterns @($cfg.disableAutoStartNamePatterns)

    $bloat = Get-SetupConfig -Name 'bloat'
    $never = @($bloat.neverRemoveNamePatterns)
    foreach ($pair in $cfg.removeBuiltInIfReplaced) {
        $ready = $false
        if ($installed.ContainsKey($pair.id)) { $ready = [bool]$installed[$pair.id] }
        if (-not $ready) { $ready = Test-WinGetPackageInstalled -Id $pair.id }
        if ($ready) {
            Remove-AppxAndProvisioned -Name $pair.appx -NeverRemove $never
        } else {
            Write-SetupLog "keep $($pair.appx); replacement $($pair.id) not installed"
        }
    }

    Write-SetupLog '=== Apps done ==='
    Write-SetupLog 'Note: Windows 11 only lets you set default apps yourself. Right-click a file, Open with -> Choose another app -> Always, for mpv, NanaZip, ImageGlass, Notepad++, and Chrome.'
}

function Set-SystemInformerIfeo {
    param([switch]$Enable, [switch]$Remove)
    $si = Get-FirstExistingPath -Candidates @(
        (Join-Path $env:ProgramFiles 'SystemInformer\SystemInformer.exe'),
        (Join-Path $env:ProgramFiles 'System Informer\SystemInformer.exe'),
        (Join-Path ${env:ProgramFiles(x86)} 'SystemInformer\SystemInformer.exe')
    )
    $key = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Image File Execution Options\taskmgr.exe'
    if ($Remove) {
        Remove-SetupRegistryValue -Path $key -Name 'Debugger'
        return
    }
    if (-not $Enable) { return }
    if (-not $si) {
        Write-SetupLog -Level WARN -Message 'System Informer exe not found; Task Manager left as-is'
        return
    }
    Set-SetupRegistry -Path $key -Name 'Debugger' -Value ('"' + $si + '"') -Type String
}

function Disable-SetupAutoStart {
    param([string[]]$Patterns)
    if (-not $Patterns) { return }
    $off = [byte[]](3, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0)
    $map = @{
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'          = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Run'          = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run'
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Run' = 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\Run32'
    }
    foreach ($runKey in $map.Keys) {
        $run = Get-ItemProperty -LiteralPath $runKey -ErrorAction SilentlyContinue
        if (-not $run) { continue }
        foreach ($prop in $run.PSObject.Properties) {
            if ($prop.Name -in @('PSPath', 'PSParentPath', 'PSChildName', 'PSDrive', 'PSProvider')) { continue }
            foreach ($pat in $Patterns) {
                if ($prop.Name -match $pat) {
                    Set-SetupRegistry -Path $map[$runKey] -Name $prop.Name -Value $off -Type Binary
                    break
                }
            }
        }
    }
}

function Invoke-WinSetupUndoIfeo {
    Set-SystemInformerIfeo -Remove
    Remove-SetupRegistryValue -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Run' -Name 'Everything'
}
