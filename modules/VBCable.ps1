function Invoke-WinSetupVBCable {
    Write-SetupLog '=== VB-Cable start ==='
    $cfg = Get-SetupConfig -Name 'vbcable'
    $existing = Get-NetAdapter -ErrorAction SilentlyContinue | Where-Object { $_.InterfaceDescription -match $cfg.deviceNamePattern }
    if ($existing) {
        Write-SetupLog ("VB-Cable already present: " + (($existing | ForEach-Object { $_.InterfaceDescription }) -join ', '))
        Write-SetupLog '=== VB-Cable done ==='
        return
    }
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message "download $($cfg.downloadUrl) and run the official VB-Cable setup (admin / reboot may be required)"
        Write-SetupLog '=== VB-Cable done (dry-run) ==='
        return
    }

    $work = Join-Path $env:PUBLIC 'win-setup-dl\vbcable'
    New-Item -ItemType Directory -Path $work -Force | Out-Null
    $zip = Join-Path $work 'VBCABLE_Driver_Pack.zip'
    Write-SetupLog "downloading official VB-Cable package"
    try {
        Invoke-WebRequest -Uri $cfg.downloadUrl -OutFile $zip -UseBasicParsing
    } catch {
        Write-SetupLog -Level ERROR -Message "download FAIL $($_.Exception.Message)"
        return
    }
    $extract = Join-Path $work 'extract'
    if (Test-Path -LiteralPath $extract) { Remove-Item -LiteralPath $extract -Recurse -Force }
    Expand-Archive -LiteralPath $zip -DestinationPath $extract -Force
    $exeName = $cfg.setupExe64
    if (-not [Environment]::Is64BitOperatingSystem) { $exeName = $cfg.setupExe32 }
    $setup = Get-ChildItem -LiteralPath $extract -Filter $exeName -Recurse | Select-Object -First 1
    if (-not $setup) {
        Write-SetupLog -Level ERROR -Message "setup exe $exeName not found in the zip"
        return
    }
    Write-SetupLog "running $($setup.FullName) (the official installer may show a prompt)"
    $p = Start-Process -FilePath $setup.FullName -ArgumentList @('-i', '-h') -PassThru -Wait -ErrorAction SilentlyContinue
    if ($p) {
        Write-SetupLog "VB-Cable setup exit=$($p.ExitCode)"
    } else {
        Write-SetupLog -Level WARN -Message 'VB-Cable setup did not start; run the extracted installer manually as Administrator, then reboot'
    }
    Write-SetupLog 'Reboot after VB-Cable install (and after uninstall). The driver is donationware from vb-audio.com; this script does not redistribute it.'
    Write-SetupLog '=== VB-Cable done ==='
}
