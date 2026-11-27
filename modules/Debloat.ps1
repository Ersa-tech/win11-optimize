function Invoke-WinSetupDebloat {
    Write-SetupLog '=== Debloat start ==='
    $bloat = Get-SetupConfig -Name 'bloat'
    $never = @($bloat.neverRemoveNamePatterns)
    foreach ($pkg in $bloat.packages) {
        Remove-AppxAndProvisioned -Name $pkg -NeverRemove $never
    }

    $wg = Get-WinGetPath
    if ($wg -and -not (Test-SetupWhatIf)) {
        $wgArgs = @('uninstall', '--name', 'Copilot', '--silent', '--accept-source-agreements', '--disable-interactivity')
        try {
            $p = Start-Process -FilePath $wg -ArgumentList $wgArgs -PassThru -WindowStyle Hidden -Wait
            Write-SetupLog "winget uninstall Copilot (desktop) exit=$($p.ExitCode)"
        } catch {
            Write-SetupLog -Level WARN -Message "Copilot desktop uninstall: $($_.Exception.Message)"
        }
    } elseif (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message 'winget uninstall Copilot'
    }

    if ($script:RemoveOneDrive) {
        Invoke-WinSetupRemoveOneDrive
    }

    Write-SetupLog '=== Debloat done ==='
}

function Invoke-WinSetupRemoveOneDrive {
    Write-SetupLog 'OneDrive: redirect Desktop/Documents/Pictures to local folders, then uninstall'
    $usf = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\User Shell Folders'
    $sf = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Shell Folders'
    $map = @{
        'Desktop'  = @('Desktop', '{754AC886-DF64-4CBA-86B5-F7FBF4FBCEF5}')
        'Documents' = @('Personal', '{F42EE2D3-909F-4907-8871-4C22FC0BF756}')
        'Pictures' = @('My Pictures', '{0DDD015D-B06C-45D5-8C4C-F59713854639}')
    }

    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message 'stop OneDrive, copy cloud folders locally, uninstall OneDrive'
        return
    }

    Get-Process -Name OneDrive -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue

    foreach ($folder in $map.Keys) {
        $local = Join-Path $env:USERPROFILE $folder
        $od = Join-Path $env:USERPROFILE "OneDrive\$folder"
        New-Item -ItemType Directory -Path $local -Force | Out-Null
        if (Test-Path -LiteralPath $od) {
            & robocopy $od $local /E /XF desktop.ini /R:1 /W:1 /NFL /NDL /NJH /NJS | Out-Null
            Write-SetupLog "copied OneDrive\$folder -> $local (robocopy $LASTEXITCODE)"
        }
        foreach ($valueName in $map[$folder]) {
            if (Get-ItemProperty -LiteralPath $usf -Name $valueName -ErrorAction SilentlyContinue) {
                Set-SetupRegistry -Path $usf -Name $valueName -Value "%USERPROFILE%\$folder" -Type ExpandString
            }
        }
    }
    Set-SetupRegistry -Path $sf -Name 'Desktop' -Value (Join-Path $env:USERPROFILE 'Desktop') -Type String
    Set-SetupRegistry -Path $sf -Name 'Personal' -Value (Join-Path $env:USERPROFILE 'Documents') -Type String
    Set-SetupRegistry -Path $sf -Name 'My Pictures' -Value (Join-Path $env:USERPROFILE 'Pictures') -Type String

    [void](Uninstall-WinGetPackage -Id 'Microsoft.OneDrive' -Name 'OneDrive')
    $setup = Get-ChildItem -Path (Join-Path $env:LOCALAPPDATA 'Microsoft\OneDrive') -Filter 'OneDriveSetup.exe' -Recurse -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($setup) {
        Start-Process -FilePath $setup.FullName -ArgumentList '/uninstall' -Wait -ErrorAction SilentlyContinue
        Write-SetupLog 'OneDriveSetup /uninstall run'
    }
    Remove-SetupRegistryValue -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Run' -Name 'OneDrive'
    foreach ($sid in @('S-1-5-19', 'S-1-5-20')) {
        $p = "Registry::HKEY_USERS\$sid\SOFTWARE\Microsoft\Windows\CurrentVersion\Run"
        Remove-SetupRegistryValue -Path $p -Name 'OneDriveSetup'
    }
    Write-SetupLog 'OneDrive startup entries cleared'
}
