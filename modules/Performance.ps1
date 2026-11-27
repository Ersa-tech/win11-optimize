function Invoke-WinSetupPerformance {
    Write-SetupLog '=== Performance start ==='

    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message 'enable Ultimate Performance power plan (fallback: High performance)'
    } else {
        $guid = $null
        $existing = powercfg /list | Out-String
        $m = [regex]::Match($existing, '([0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12})[^\r\n]*Ultimate Performance')
        if ($m.Success) {
            $guid = $m.Groups[1].Value
        } else {
            $o = powercfg -duplicatescheme e9a42b02-d5df-448d-aa00-03f14749eb61 2>&1 | Out-String
            $m2 = [regex]::Match($o, '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}')
            if ($m2.Success) { $guid = $m2.Value }
        }
        if ($guid) {
            powercfg /setactive $guid
            Write-SetupLog "power plan Ultimate Performance active ($guid)"
        } else {
            powercfg /setactive 8c5e7fda-e8bf-4a96-9a85-a6e23a8c635c
            Write-SetupLog 'Ultimate Performance unavailable; High performance set'
        }
        Write-SetupLog ("active scheme: " + (powercfg /getactivescheme))
    }

    # HwSchMode: 2 = on, 1 = off. Takes effect after a reboot.
    Set-SetupRegistry -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name 'HwSchMode' -Value 2

    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'AutoGameModeEnabled' -Value 1
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'AllowAutoGameMode' -Value 1
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\GameBar' -Name 'UseNexusForGameBarEnabled' -Value 0
    Set-SetupRegistry -Path 'HKCU:\System\GameConfigStore' -Name 'GameDVR_Enabled' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'AppCaptureEnabled' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'HistoricalCaptureEnabled' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\GameDVR' -Name 'AudioCaptureEnabled' -Value 0

    $ss = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\StorageSense\Parameters\StoragePolicy'
    Set-SetupRegistry -Path $ss -Name '01' -Value 1          # Storage Sense on
    Set-SetupRegistry -Path $ss -Name '2048' -Value 30       # run monthly
    Set-SetupRegistry -Path $ss -Name '04' -Value 1          # delete temp files
    Set-SetupRegistry -Path $ss -Name '08' -Value 1          # recycle bin
    Set-SetupRegistry -Path $ss -Name '256' -Value 30        # recycle bin older than 30 days
    Set-SetupRegistry -Path $ss -Name '32' -Value 0          # Downloads: never
    Set-SetupRegistry -Path $ss -Name '512' -Value 0

    # Enhance pointer precision off (raw mouse for games). Sensitivity is left alone.
    Set-SetupRegistry -Path 'HKCU:\Control Panel\Mouse' -Name 'MouseSpeed' -Value '0' -Type String
    Set-SetupRegistry -Path 'HKCU:\Control Panel\Mouse' -Name 'MouseThreshold1' -Value '0' -Type String
    Set-SetupRegistry -Path 'HKCU:\Control Panel\Mouse' -Name 'MouseThreshold2' -Value '0' -Type String

    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message 'set pagefile to system-managed; TRIM C:'
    } else {
        try {
            $cs = Get-CimInstance Win32_ComputerSystem
            if (-not $cs.AutomaticManagedPagefile) {
                Set-CimInstance -InputObject $cs -Property @{ AutomaticManagedPagefile = $true }
                Write-SetupLog 'pagefile set to system-managed'
            } else {
                Write-SetupLog 'pagefile already system-managed'
            }
        } catch {
            Write-SetupLog -Level ERROR -Message "pagefile FAIL $($_.Exception.Message)"
        }
        try {
            Optimize-Volume -DriveLetter C -ReTrim -ErrorAction Stop
            Write-SetupLog 'C: retrim done'
        } catch {
            Write-SetupLog -Level WARN -Message "retrim FAIL $($_.Exception.Message)"
        }
    }

    Write-SetupLog 'HAGS (hardware-accelerated GPU scheduling) needs a reboot to take effect.'
    Write-SetupLog '=== Performance done ==='
}

function Invoke-WinSetupUndoPerformance {
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message 'restore Balanced power plan; turn HAGS off'
        return
    }
    try {
        powercfg /setactive 381b4222-f694-41f0-9685-ff5bb260df2e
        Write-SetupLog 'power plan set to Balanced'
    } catch {
        Write-SetupLog -Level ERROR -Message "power plan restore FAIL $($_.Exception.Message)"
    }
    Set-SetupRegistry -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers' -Name 'HwSchMode' -Value 1
    Write-SetupLog 'HAGS set to off (reboot required). Game Mode, Storage Sense, and mouse settings were left as-is; change them in Settings if you want the defaults back.'
}
