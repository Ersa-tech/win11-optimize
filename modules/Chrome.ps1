function Invoke-WinSetupChrome {
    Write-SetupLog '=== Chrome policies start ==='
    $cfg = Get-SetupConfig -Name 'chrome-policies'
    $path = $cfg.policyPath
    $policies = $cfg.policies
    $names = $policies.PSObject.Properties.Name
    foreach ($name in $names) {
        $val = $policies.$name
        Set-SetupRegistry -Path $path -Name $name -Value $val -Type DWord
    }

    if ($cfg.deleteOnDeviceModelFolder) {
        $od = Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data\OptGuideOnDeviceModel'
        if (Test-Path -LiteralPath $od) {
            if (Test-SetupWhatIf) {
                Write-SetupLog -Level WHATIF -Message "delete $od"
            } else {
                Get-Process -Name chrome -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
                Start-Sleep -Seconds 2
                Remove-Item -LiteralPath $od -Recurse -Force -ErrorAction SilentlyContinue
                Write-SetupLog "deleted OptGuideOnDeviceModel: $(-not (Test-Path -LiteralPath $od))"
            }
        } else {
            Write-SetupLog 'no Chrome on-device model folder'
        }
    }

    if (-not (Test-SetupWhatIf)) {
        $bad = @()
        foreach ($name in $names) {
            $current = (Get-ItemProperty -LiteralPath $path -Name $name -ErrorAction SilentlyContinue).$name
            if ("$current" -ne "$($policies.$name)") { $bad += $name }
        }
        $mismatch = 'none'
        if ($bad.Count -gt 0) { $mismatch = ($bad -join ',') }
        Write-SetupLog ("Chrome policy verify: {0} set, mismatches: {1}" -f $names.Count, $mismatch)
    }
    Write-SetupLog 'Chrome will show a "managed by your organization" notice. Updates are not disabled.'
    Write-SetupLog '=== Chrome policies done ==='
}

function Invoke-WinSetupUndoChrome {
    $cfg = Get-SetupConfig -Name 'chrome-policies'
    $path = $cfg.policyPath
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "remove Chrome policy key $path"
        return
    }
    if (Test-Path -LiteralPath $path) {
        Remove-Item -LiteralPath $path -Recurse -Force
        Write-SetupLog "removed Chrome policy key $path"
    } else {
        Write-SetupLog 'Chrome policy key not present'
    }
}
