function Invoke-WinSetupRemoveEdge {
    Write-SetupLog '=== Remove Edge start (WebView2 is kept) ==='
    $edgeRoot = 'C:\Program Files (x86)\Microsoft\Edge\Application'
    $webviewDir = 'C:\Program Files (x86)\Microsoft\EdgeWebView\Application'

    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message 'uninstall Edge Chromium, block reinstall, keep WebView2 and EdgeUpdate'
        Write-SetupLog '=== Remove Edge done (dry-run) ==='
        return
    }

    Get-Process -Name msedge, MicrosoftEdgeUpdate -ErrorAction SilentlyContinue | Where-Object { $_.Path -notmatch 'EdgeWebView' } | Stop-Process -Force -ErrorAction SilentlyContinue
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdateDev' -Name 'AllowUninstall' -Value 1

    # Windows blocks uninstall unless a legacy MicrosoftEdge.exe stub exists.
    $sa = 'C:\Windows\SystemApps\Microsoft.MicrosoftEdge_8wekyb3d8bbwe'
    $stub = Join-Path $sa 'MicrosoftEdge.exe'
    $madeStub = $false
    if (-not (Test-Path -LiteralPath $sa)) {
        try { New-Item -ItemType Directory -Path $sa -Force | Out-Null } catch { Write-SetupLog -Level WARN -Message $_.Exception.Message }
    }
    if (-not (Test-Path -LiteralPath $stub)) {
        try {
            New-Item -ItemType File -Path $stub -Force -ErrorAction Stop | Out-Null
            $madeStub = $true
            Write-SetupLog 'created empty MicrosoftEdge.exe stub'
        } catch {
            Write-SetupLog -Level WARN -Message "stub create skipped: $($_.Exception.Message)"
        }
    }

    $setup = Get-ChildItem -Path (Join-Path $edgeRoot '*\Installer\setup.exe') -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
    if ($setup) {
        $p = Start-Process -FilePath $setup.FullName -ArgumentList @('--uninstall', '--system-level', '--verbose-logging', '--force-uninstall') -PassThru -Wait
        Write-SetupLog "Edge setup.exe uninstall exit=$($p.ExitCode) (19 = uninstalled, 93 = blocked)"
    } else {
        Write-SetupLog 'Edge setup.exe not found'
    }
    Start-Sleep -Seconds 5
    if ($madeStub) { Remove-Item -LiteralPath $stub -Force -ErrorAction SilentlyContinue }

    Get-AppxPackage -AllUsers -Name 'Microsoft.MicrosoftEdge.Stable' -ErrorAction SilentlyContinue | ForEach-Object {
        try {
            Remove-AppxPackage -Package $_.PackageFullName -AllUsers -ErrorAction Stop
            Write-SetupLog 'removed appx Microsoft.MicrosoftEdge.Stable'
        } catch {
            Write-SetupLog -Level WARN -Message "appx Edge.Stable remove: $($_.Exception.Message)"
        }
    }
    Get-AppxProvisionedPackage -Online -ErrorAction SilentlyContinue | Where-Object { $_.DisplayName -like '*MicrosoftEdge*' } | ForEach-Object {
        try {
            Remove-AppxProvisionedPackage -Online -PackageName $_.PackageName -ErrorAction Stop | Out-Null
            Write-SetupLog "deprovisioned $($_.DisplayName)"
        } catch { Write-SetupLog -Level WARN -Message $_.Exception.Message }
    }

    # Block Edge Stable reinstall; explicitly allow WebView2 updates.
    # {56EB18F8-B008-4CBD-B6D2-8C97FE7E9062} = Edge Stable
    # {F3017226-FE2A-4295-8BDF-00C3A9A7E4C5} = WebView2 Runtime
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Microsoft\EdgeUpdate' -Name 'DoNotUpdateToEdgeWithChromium' -Value 1
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate' -Name 'DoNotUpdateToEdgeWithChromium' -Value 1
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate' -Name 'Install{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}' -Value 0
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate' -Name 'Install{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' -Value 1
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate' -Name 'Update{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}' -Value 1

    $lnks = @(
        (Join-Path $env:PUBLIC 'Desktop\Microsoft Edge.lnk'),
        (Join-Path $env:USERPROFILE 'Desktop\Microsoft Edge.lnk'),
        (Join-Path $env:ProgramData 'Microsoft\Windows\Start Menu\Programs\Microsoft Edge.lnk'),
        (Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Microsoft Edge.lnk'),
        (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\Microsoft Edge.lnk'),
        (Join-Path $env:APPDATA 'Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar\Microsoft Edge.lnk')
    )
    foreach ($l in $lnks) {
        if (Test-Path -LiteralPath $l) {
            Remove-Item -LiteralPath $l -Force
            Write-SetupLog "removed shortcut $l"
        }
    }
    $run = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run'
    $props = Get-ItemProperty -LiteralPath $run -ErrorAction SilentlyContinue
    if ($props) {
        foreach ($p in $props.PSObject.Properties) {
            if ($p.Name -like 'MicrosoftEdgeAutoLaunch*') {
                Remove-SetupRegistryValue -Path $run -Name $p.Name
            }
        }
    }

    $edgeLeft = Test-Path -LiteralPath (Join-Path $edgeRoot 'msedge.exe')
    $wv = Test-Path -LiteralPath $webviewDir
    $svc = Get-Service -Name edgeupdate -ErrorAction SilentlyContinue
    $svcState = 'missing'
    if ($svc) { $svcState = $svc.StartType }
    Write-SetupLog "Edge msedge.exe still present: $edgeLeft ; WebView2 present: $wv ; edgeupdate service: $svcState"
    Write-SetupLog '=== Remove Edge done ==='
}

function Invoke-WinSetupUndoRemoveEdge {
    Write-SetupLog 'Removing Edge reinstall blocks (this does not reinstall Edge).'
    Remove-SetupRegistryValue -Path 'HKLM:\SOFTWARE\Microsoft\EdgeUpdate' -Name 'DoNotUpdateToEdgeWithChromium'
    Remove-SetupRegistryValue -Path 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate' -Name 'DoNotUpdateToEdgeWithChromium'
    Remove-SetupRegistryValue -Path 'HKLM:\SOFTWARE\Policies\Microsoft\EdgeUpdate' -Name 'Install{56EB18F8-B008-4CBD-B6D2-8C97FE7E9062}'
    Remove-SetupRegistryValue -Path 'HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdateDev' -Name 'AllowUninstall'
    Write-SetupLog 'WebView2 Install/Update policies were left allowing updates. Reinstall Edge from Microsoft if you want the browser back.'
}
