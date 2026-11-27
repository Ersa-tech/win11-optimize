function Invoke-WinSetupUpdates {
    Write-SetupLog '=== Updates start ==='
    if (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message 'update Defender signatures, winget upgrade --all, Windows Update (software only), Store app scan'
        Write-SetupLog '=== Updates done (dry-run) ==='
        return
    }

    try {
        Update-MpSignature -ErrorAction Stop
        Write-SetupLog 'Defender signatures updated'
    } catch {
        Write-SetupLog -Level WARN -Message "Defender update FAIL $($_.Exception.Message)"
    }

    $wg = Get-WinGetPath
    if ($wg) {
        Write-SetupLog 'winget upgrade --all'
        $p = Start-Process -FilePath $wg -ArgumentList @('upgrade', '--all', '--silent', '--accept-package-agreements', '--accept-source-agreements', '--disable-interactivity') -PassThru -WindowStyle Hidden -Wait
        Write-SetupLog "winget upgrade --all exit=$($p.ExitCode)"
    } else {
        Write-SetupLog -Level WARN -Message 'winget not found; skip app upgrades'
    }

    try {
        $sess = New-Object -ComObject Microsoft.Update.Session
        $srch = $sess.CreateUpdateSearcher()
        $res = $srch.Search("IsInstalled=0 and IsHidden=0 and Type='Software'")
        Write-SetupLog "Windows Update: $($res.Updates.Count) pending software updates"
        if ($res.Updates.Count -gt 0) {
            $col = New-Object -ComObject Microsoft.Update.UpdateColl
            foreach ($u in $res.Updates) {
                if (-not $u.EulaAccepted) { $u.AcceptEula() }
                [void]$col.Add($u)
                Write-SetupLog ("  WU: " + $u.Title)
            }
            $dl = $sess.CreateUpdateDownloader(); $dl.Updates = $col
            $dr = $dl.Download()
            Write-SetupLog "WU download result=$($dr.ResultCode)"
            $ins = $sess.CreateUpdateInstaller(); $ins.Updates = $col
            $ir = $ins.Install()
            Write-SetupLog "WU install result=$($ir.ResultCode) rebootRequired=$($ir.RebootRequired)"
        }
    } catch {
        Write-SetupLog -Level ERROR -Message "Windows Update FAIL $($_.Exception.Message)"
    }

    try {
        Get-CimInstance -Namespace 'root\cimv2\mdm\dmmap' -ClassName 'MDM_EnterpriseModernAppManagement_AppManagement01' -ErrorAction Stop |
            Invoke-CimMethod -MethodName UpdateScanMethod -ErrorAction Stop | Out-Null
        Write-SetupLog 'Store app update scan triggered'
    } catch {
        Write-SetupLog "Store update scan not available: $($_.Exception.Message)"
    }

    $rb = (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') -or
          (Test-Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending')
    Write-SetupLog "reboot pending=$rb"
    Write-SetupLog '=== Updates done ==='
}
