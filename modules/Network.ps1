function Get-SetupPrimaryAdapter {
    param([string]$PreferredPattern)
    $physical = @(Get-NetAdapter -Physical -ErrorAction SilentlyContinue | Where-Object { $_.Status -eq 'Up' })
    $ethernet = @($physical | Where-Object { $_.PhysicalMediaType -eq '802.3' -or $_.MediaType -eq '802.3' })
    if ($PreferredPattern) {
        $match = @($ethernet | Where-Object { $_.InterfaceDescription -match $PreferredPattern })
        if ($match.Count -gt 0) { return $match[0] }
        $match = @($physical | Where-Object { $_.InterfaceDescription -match $PreferredPattern })
        if ($match.Count -gt 0) { return $match[0] }
    }
    if ($ethernet.Count -gt 0) { return $ethernet[0] }
    if ($physical.Count -gt 0) { return $physical[0] }
    return $null
}

function Invoke-WinSetupNetwork {
    Write-SetupLog '=== Network start ==='
    $cfg = Get-SetupConfig -Name 'network'
    $nic = Get-SetupPrimaryAdapter -PreferredPattern $cfg.preferredAdapterPattern
    if (-not $nic) {
        Write-SetupLog -Level ERROR -Message 'no physical network adapter found'
        return
    }
    $n = $nic.Name
    Write-SetupLog "adapter: $n | $($nic.InterfaceDescription) | driver $($nic.DriverVersion) $($nic.DriverDate) by $($nic.DriverProvider) | link $($nic.LinkSpeed)"

    $props = Get-NetAdapterAdvancedProperty -Name $n -AllProperties -ErrorAction SilentlyContinue
    $want = $cfg.advancedProperties
    foreach ($k in $want.PSObject.Properties.Name) {
        $p = $props | Where-Object { $_.RegistryKeyword -eq $k } | Select-Object -First 1
        if (-not $p) { continue }
        if (Test-SetupWhatIf) {
            Write-SetupLog -Level WHATIF -Message "set $k=$($want.$k) on $n (was $($p.DisplayValue))"
            continue
        }
        try {
            Set-NetAdapterAdvancedProperty -Name $n -RegistryKeyword $k -RegistryValue $want.$k -NoRestart -ErrorAction Stop
            Write-SetupLog "set $k=$($want.$k) (was $($p.DisplayValue))"
        } catch {
            Write-SetupLog -Level ERROR -Message "FAIL $k : $($_.Exception.Message)"
        }
    }

    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "disable NIC power saving on $n; DNS=$($cfg.dns -join ', ')"
    } else {
        try {
            Set-NetAdapterPowerManagement -Name $n -AllowComputerToTurnOffDevice Disabled -SelectiveSuspend Disabled -DeviceSleepOnDisconnect Disabled -NoRestart -ErrorAction Stop
            Write-SetupLog 'power mgmt: allow-turn-off disabled'
        } catch {
            Write-SetupLog -Level WARN -Message "power mgmt cmdlet: $($_.Exception.Message)"
        }
        try {
            $cls = 'HKLM:\SYSTEM\CurrentControlSet\Control\Class\{4d36e972-e325-11ce-bfc1-08002be10318}'
            Get-ChildItem $cls -ErrorAction SilentlyContinue | ForEach-Object {
                $q = Get-ItemProperty $_.PSPath -ErrorAction SilentlyContinue
                if ($q.NetCfgInstanceId -eq $nic.InterfaceGuid) {
                    Set-ItemProperty -Path $_.PSPath -Name PnPCapabilities -Value ([int]$cfg.pnpCapabilities) -Type DWord
                    Write-SetupLog "PnPCapabilities=$($cfg.pnpCapabilities) on $($_.PSChildName)"
                }
            }
        } catch {
            Write-SetupLog -Level ERROR -Message "PnPCapabilities FAIL $($_.Exception.Message)"
        }
        try {
            $servers = @($cfg.dns)
            Set-DnsClientServerAddress -InterfaceAlias $n -ServerAddresses $servers -ErrorAction Stop
            Clear-DnsClientCache
            Write-SetupLog ("DNS set to " + ($servers -join ', '))
        } catch {
            Write-SetupLog -Level ERROR -Message "DNS FAIL $($_.Exception.Message)"
        }
        if ($cfg.restartAdapter) {
            Restart-NetAdapter -Name $n -Confirm:$false
            Start-Sleep -Seconds 8
            $nic = Get-NetAdapter -Name $n
            Write-SetupLog "after restart: status=$($nic.Status) link=$($nic.LinkSpeed)"
        }
        if ($cfg.dnsTestHost) {
            try {
                $t = Resolve-DnsName $cfg.dnsTestHost -ErrorAction Stop | Select-Object -First 1
                Write-SetupLog "DNS test ok: $($cfg.dnsTestHost) -> $($t.IPAddress)"
            } catch {
                Write-SetupLog -Level WARN -Message "DNS test FAIL $($_.Exception.Message)"
            }
        }
    }
    Write-SetupLog '=== Network done ==='
}

function Invoke-WinSetupUndoNetwork {
    $cfg = Get-SetupConfig -Name 'network'
    $nic = Get-SetupPrimaryAdapter -PreferredPattern $cfg.preferredAdapterPattern
    if (-not $nic) {
        Write-SetupLog -Level WARN -Message 'no adapter found to restore'
        return
    }
    $n = $nic.Name
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "reset DNS on $n to DHCP; re-enable NIC power management"
        return
    }
    try {
        Set-DnsClientServerAddress -InterfaceAlias $n -ResetServerAddresses -ErrorAction Stop
        Clear-DnsClientCache
        Write-SetupLog "DNS on $n reset to automatic (DHCP)"
    } catch {
        Write-SetupLog -Level ERROR -Message "DNS reset FAIL $($_.Exception.Message)"
    }
    try {
        Set-NetAdapterPowerManagement -Name $n -AllowComputerToTurnOffDevice Enabled -NoRestart -ErrorAction SilentlyContinue
        Write-SetupLog "NIC power management restored on $n"
    } catch {
        Write-SetupLog -Level WARN -Message $_.Exception.Message
    }
    Write-SetupLog 'Advanced NIC properties (EEE, flow control, interrupt moderation) were driver-specific and are not auto-restored. Reset them in the adapter property sheet or Device Manager if needed.'
}
