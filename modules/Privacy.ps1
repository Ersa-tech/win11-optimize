function Invoke-WinSetupPrivacy {
    Write-SetupLog '=== Privacy start ==='

    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection' -Name 'AllowTelemetry' -Value 1
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Policies\DataCollection' -Name 'MaxTelemetryAllowed' -Value 1

    Set-SetupRegistry -Path 'HKCU:\Software\Policies\Microsoft\Windows\Explorer' -Name 'DisableSearchBoxSuggestions' -Value 1
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Dsh' -Name 'AllowNewsAndInterests' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Policies\Microsoft\Windows\WindowsCopilot' -Name 'TurnOffWindowsCopilot' -Value 1
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsCopilot' -Name 'TurnOffWindowsCopilot' -Value 1
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' -Name 'DisableAIDataAnalysis' -Value 1
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' -Name 'AllowRecallEnablement' -Value 0
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsAI' -Name 'DisableClickToDo' -Value 1
    Set-SetupRegistry -Path 'HKCU:\Software\Policies\Microsoft\Windows\WindowsAI' -Name 'DisableAIDataAnalysis' -Value 1
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced' -Name 'TaskbarMn' -Value 0

    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' -Name 'StartupBoostEnabled' -Value 0
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' -Name 'BackgroundModeEnabled' -Value 0
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Edge' -Name 'HubsSidebarEnabled' -Value 0

    if (-not (Test-SetupWhatIf)) {
        try {
            $rf = Get-WindowsOptionalFeature -Online -FeatureName Recall -ErrorAction Stop
            if ($rf.State -eq 'Enabled') {
                Disable-WindowsOptionalFeature -Online -FeatureName Recall -NoRestart -ErrorAction Stop | Out-Null
                Write-SetupLog 'Recall feature disabled'
            } else {
                Write-SetupLog "Recall feature state: $($rf.State)"
            }
        } catch {
            Write-SetupLog 'Recall feature not present on this PC'
        }
    } else {
        Write-SetupLog -Level WHATIF -Message 'disable optional Windows feature Recall if enabled'
    }

    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' -Name 'DisableWindowsConsumerFeatures' -Value 1
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' -Name 'DisableConsumerAccountStateContent' -Value 1
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\CloudContent' -Name 'DisableSoftLanding' -Value 1
    Set-SetupRegistry -Path 'HKCU:\Software\Policies\Microsoft\Windows\CloudContent' -Name 'DisableWindowsSpotlightFeatures' -Value 1
    Set-SetupRegistry -Path 'HKCU:\Software\Policies\Microsoft\Windows\CloudContent' -Name 'DisableTailoredExperiencesWithDiagnosticData' -Value 1
    Set-SetupRegistry -Path 'HKCU:\Software\Policies\Microsoft\Windows\CloudContent' -Name 'DisableThirdPartySuggestions' -Value 1

    $cdm = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\ContentDeliveryManager'
    $cdmNames = @(
        'SubscribedContent-338387Enabled', 'SubscribedContent-338388Enabled', 'SubscribedContent-338389Enabled',
        'SubscribedContent-338393Enabled', 'SubscribedContent-353694Enabled', 'SubscribedContent-353696Enabled',
        'SubscribedContent-353698Enabled', 'SubscribedContent-310093Enabled', 'SubscribedContent-314563Enabled',
        'SubscribedContent-280815Enabled', 'SystemPaneSuggestionsEnabled', 'SilentInstalledAppsEnabled',
        'SoftLandingEnabled', 'RotatingLockScreenOverlayEnabled', 'RotatingLockScreenEnabled',
        'OemPreInstalledAppsEnabled', 'PreInstalledAppsEnabled', 'PreInstalledAppsEverEnabled',
        'FeatureManagementEnabled', 'ContentDeliveryAllowed'
    )
    foreach ($n in $cdmNames) { Set-SetupRegistry -Path $cdm -Name $n -Value 0 }

    $adv = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced'
    Set-SetupRegistry -Path $adv -Name 'Start_IrisRecommendations' -Value 0
    Set-SetupRegistry -Path $adv -Name 'ShowSyncProviderNotifications' -Value 0
    Set-SetupRegistry -Path $adv -Name 'Start_AccountNotifications' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\UserProfileEngagement' -Name 'ScoobeSystemSettingEnabled' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Notifications\Settings\Windows.SystemToast.Suggested' -Name 'Enabled' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\AdvertisingInfo' -Name 'Enabled' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Privacy' -Name 'TailoredExperiencesWithDiagnosticDataEnabled' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Input\TIPC' -Name 'Enabled' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' -Name 'BingSearchEnabled' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' -Name 'CortanaConsent' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\SearchSettings' -Name 'IsDynamicSearchBoxEnabled' -Value 0

    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name 'EnableActivityFeed' -Value 0
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name 'PublishUserActivities' -Value 0
    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\System' -Name 'UploadUserActivities' -Value 0

    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' -Name 'Value' -Value 'Deny' -Type String
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\CapabilityAccessManager\ConsentStore\location' -Name 'Value' -Value 'Deny' -Type String

    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\InputPersonalization' -Name 'RestrictImplicitInkCollection' -Value 1
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\InputPersonalization' -Name 'RestrictImplicitTextCollection' -Value 1
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\InputPersonalization\TrainedDataStore' -Name 'HarvestContacts' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Personalization\Settings' -Name 'AcceptedPrivacyPolicy' -Value 0
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Speech_OneCore\Settings\OnlineSpeechPrivacy' -Name 'HasAccepted' -Value 0

    Set-SetupRegistry -Path 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\AdvertisingInfo' -Name 'DisabledByGroupPolicy' -Value 1
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Siuf\Rules' -Name 'NumberOfSIUFInPeriod' -Value 0

    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\BackgroundAccessApplications' -Name 'GlobalUserDisabled' -Value 1
    Set-SetupRegistry -Path 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Search' -Name 'BackgroundAppGlobalToggle' -Value 0

    $cfg = Get-SetupConfig -Name 'services-tasks'
    foreach ($t in $cfg.disableTasks) {
        Disable-SetupScheduledTask -TaskPath $t.path -TaskName $t.name
    }
    if ($cfg.disableSoftLandingTasks -and -not (Test-SetupWhatIf)) {
        Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskPath -like '\SoftLanding\*' -and $_.State -ne 'Disabled' } | ForEach-Object {
            try {
                Disable-ScheduledTask -InputObject $_ -ErrorAction Stop | Out-Null
                Write-SetupLog "task disabled (Windows tips/promos): $($_.TaskName)"
            } catch {
                Write-SetupLog -Level ERROR -Message "FAIL SoftLanding task: $($_.Exception.Message)"
            }
        }
    } elseif (Test-SetupWhatIf) {
        Write-SetupLog -Level WHATIF -Message 'disable SoftLanding scheduled tasks'
    }
    if (-not (Test-SetupWhatIf)) {
        foreach ($pat in $cfg.disableTaskNamePatterns) {
            Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskName -match $pat } | ForEach-Object {
                Disable-ScheduledTask -InputObject $_ -ErrorAction SilentlyContinue | Out-Null
                Write-SetupLog "task disabled: $($_.TaskPath)$($_.TaskName)"
            }
        }
    }

    foreach ($s in $cfg.disableServices) { Set-SetupServiceStartup -Name $s -StartupType Disabled -Stop }
    if ($cfg.disableSysMainOnSsd) {
        $media = $null
        try {
            $part = Get-Partition -DriveLetter C -ErrorAction SilentlyContinue
            if ($part) {
                $disk = Get-PhysicalDisk -ErrorAction SilentlyContinue | Where-Object { $_.DeviceId -eq $part.DiskNumber }
                if ($disk) { $media = $disk.MediaType }
            }
        } catch {
            Write-SetupLog -Level WARN -Message "could not read disk media type: $($_.Exception.Message)"
        }
        Write-SetupLog "C: media type: $media"
        if ($media -eq 'SSD' -or $media -eq 'Unspecified' -or -not $media) {
            Set-SetupServiceStartup -Name 'SysMain' -StartupType Disabled -Stop
        } else {
            Write-SetupLog 'SysMain left alone (C: is not an SSD)'
        }
    }
    foreach ($s in $cfg.manualServices) {
        $stop = $cfg.stopIfSetToManual -contains $s
        if ($stop) {
            Set-SetupServiceStartup -Name $s -StartupType Manual -Stop
        } else {
            Set-SetupServiceStartup -Name $s -StartupType Manual
        }
    }
    foreach ($s in $cfg.delayedAutoServices) {
        Set-SetupServiceStartup -Name $s -StartupType AutomaticDelayedStart
    }

    Write-SetupLog '=== Privacy done ==='
}
