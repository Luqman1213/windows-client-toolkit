#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0.0' }

BeforeAll {
    # Stubs with the real parameter names, used only where the PrintManagement module is missing
    if (-not (Get-Command Add-Printer -ErrorAction SilentlyContinue)) {
        function global:Get-Printer { [CmdletBinding()] param() }
        function global:Add-Printer { [CmdletBinding()] param($Name, $ConnectionName, $DriverName, $PortName) }
        function global:Get-PrinterPort { [CmdletBinding()] param($Name) }
        function global:Add-PrinterPort { [CmdletBinding()] param($Name, $PrinterHostAddress) }
    }
    $root = Split-Path -Parent $PSScriptRoot
    Import-Module (Join-Path $root 'src\ClientOps\ClientOps.psd1') -Force
    Mock -ModuleName ClientOps Write-OpsLog { }
}

Describe 'Module' {
    It 'exports the documented functions' {
        $cmds = (Get-Command -Module ClientOps).Name
        foreach ($f in 'Get-ClientInventory', 'Get-InstalledSoftware', 'Install-SoftwarePackage', 'Invoke-SoftwareDeployment',
                       'Test-PendingReboot', 'Get-PatchCompliance', 'Install-LocationPrinter', 'Get-HardwareLifecycle') {
            $cmds | Should -Contain $f
        }
    }

    It 'has comment-based help with an example for every function' {
        foreach ($f in (Get-Command -Module ClientOps)) {
            $help = Get-Help $f.Name -Full
            $help.Synopsis | Should -Not -BeNullOrEmpty
            if ($f.Name -ne 'Test-PendingReboot') { $help.Examples | Should -Not -BeNullOrEmpty }
        }
    }
}

Describe 'Get-ClientInventory' {
    It 'returns hardware data for an online client' {
        Mock -ModuleName ClientOps Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_ComputerSystem' } {
            [PSCustomObject]@{ Manufacturer = 'HP'; Model = 'EliteBook 840'; TotalPhysicalMemory = 16GB }
        }
        Mock -ModuleName ClientOps Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_OperatingSystem' } {
            [PSCustomObject]@{ Caption = 'Microsoft Windows 11 Enterprise'; BuildNumber = '22631'; LastBootUpTime = (Get-Date).AddDays(-2) }
        }
        Mock -ModuleName ClientOps Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_BIOS' } {
            [PSCustomObject]@{ SerialNumber = 'CZC1234' }
        }
        Mock -ModuleName ClientOps Get-CimInstance -ParameterFilter { $ClassName -eq 'Win32_LogicalDisk' } {
            [PSCustomObject]@{ FreeSpace = 100GB; Size = 250GB }
        }
        $r = Get-ClientInventory -ComputerName 'PC001'
        $r.Status | Should -Be 'Online'
        $r.RamGB | Should -Be 16
        $r.DiskFreePct | Should -Be 40
        $r.SerialNumber | Should -Be 'CZC1234'
    }

    It 'marks unreachable clients as offline and continues' {
        Mock -ModuleName ClientOps Get-CimInstance { throw 'RPC server unavailable' }
        $r = @(Get-ClientInventory -ComputerName 'PC404', 'PC405')
        $r.Count | Should -Be 2
        $r.Status | Should -Not -Contain 'Online'
    }
}

Describe 'Install-SoftwarePackage' {
    BeforeEach { Mock -ModuleName ClientOps Start-Sleep { } }

    It 'installs an MSI silently with msiexec and logging' {
        Mock -ModuleName ClientOps Start-Process { [PSCustomObject]@{ ExitCode = 0 } }
        $r = Install-SoftwarePackage -Path 'C:\pkg\app.msi'
        $r.Result | Should -Be 'Success'
        Should -Invoke -ModuleName ClientOps Start-Process -Times 1 -ParameterFilter {
            $FilePath -eq 'msiexec.exe' -and $ArgumentList -like '/i "C:\pkg\app.msi" /qn /norestart /l*v*'
        }
    }

    It 'reports reboot required for exit code 3010' {
        Mock -ModuleName ClientOps Start-Process { [PSCustomObject]@{ ExitCode = 3010 } }
        (Install-SoftwarePackage -Path 'C:\pkg\app.msi').Result | Should -Be 'SuccessRebootRequired'
    }

    It 'retries when another installation is running (1618)' {
        $global:installCalls = 0
        Mock -ModuleName ClientOps Start-Process {
            $global:installCalls++
            if ($global:installCalls -eq 1) { [PSCustomObject]@{ ExitCode = 1618 } } else { [PSCustomObject]@{ ExitCode = 0 } }
        }
        $r = Install-SoftwarePackage -Path 'C:\pkg\app.exe' -Arguments '/S'
        $r.Attempts | Should -Be 2
        $r.Result | Should -Be 'Success'
    }

    It 'reports failure for other exit codes' {
        Mock -ModuleName ClientOps Start-Process { [PSCustomObject]@{ ExitCode = 1603 } }
        (Install-SoftwarePackage -Path 'C:\pkg\app.msi').Result | Should -Be 'Failed'
    }

    It 'rejects unsupported package types' {
        { Install-SoftwarePackage -Path 'C:\pkg\app.zip' } | Should -Throw '*Unsupported*'
    }

    It 'does nothing with -WhatIf' {
        Mock -ModuleName ClientOps Start-Process { [PSCustomObject]@{ ExitCode = 0 } }
        Install-SoftwarePackage -Path 'C:\pkg\app.msi' -WhatIf
        Should -Invoke -ModuleName ClientOps Start-Process -Times 0
    }
}

Describe 'Invoke-SoftwareDeployment' {
    BeforeAll {
        $manifest = Join-Path $TestDrive 'packages.json'
        @{
            packageRoot = 'C:\pkg'
            packages    = @(
                @{ name = 'Current'; file = 'a.msi'; version = '2.0'; arguments = ''; detection = @{ displayName = 'Current*' } },
                @{ name = 'Old'; file = 'b.msi'; version = '3.1'; arguments = ''; detection = @{ displayName = 'Old*' } },
                @{ name = 'Missing'; file = 'c.exe'; version = '1.0'; arguments = '/S'; detection = @{ displayName = 'Missing*' } }
            )
        } | ConvertTo-Json -Depth 5 | Set-Content -Path $manifest -Encoding UTF8
    }

    BeforeEach {
        Mock -ModuleName ClientOps Get-InstalledSoftware -ParameterFilter { $Name -eq 'Current*' } { [PSCustomObject]@{ Name = 'Current'; Version = '2.0.1' } }
        Mock -ModuleName ClientOps Get-InstalledSoftware -ParameterFilter { $Name -eq 'Old*' } { [PSCustomObject]@{ Name = 'Old'; Version = '3.0' } }
        Mock -ModuleName ClientOps Get-InstalledSoftware -ParameterFilter { $Name -eq 'Missing*' } { }
        Mock -ModuleName ClientOps Install-SoftwarePackage { [PSCustomObject]@{ Result = 'Success' } }
    }

    It 'skips compliant, updates outdated and installs missing packages' {
        $r = Invoke-SoftwareDeployment -ManifestPath $manifest
        ($r | Where-Object Package -eq 'Current').Action | Should -Be 'Skipped'
        ($r | Where-Object Package -eq 'Old').Action | Should -Be 'Update'
        ($r | Where-Object Package -eq 'Missing').Action | Should -Be 'Install'
        Should -Invoke -ModuleName ClientOps Install-SoftwarePackage -Times 2
    }

    It 'installs nothing with -WhatIf' {
        $null = Invoke-SoftwareDeployment -ManifestPath $manifest -WhatIf
        Should -Invoke -ModuleName ClientOps Install-SoftwarePackage -Times 0
    }
}

Describe 'Test-PendingReboot / Get-PatchCompliance' {
    It 'detects a pending reboot from Windows Update' {
        Mock -ModuleName ClientOps Test-Path { $Path -like '*WindowsUpdate*' }
        Mock -ModuleName ClientOps Get-ItemProperty { }
        $r = Test-PendingReboot
        $r.RebootPending | Should -BeTrue
        $r.Reasons | Should -Be 'WindowsUpdate'
    }

    It 'reports no reboot when no indicator is set' {
        Mock -ModuleName ClientOps Test-Path { $false }
        Mock -ModuleName ClientOps Get-ItemProperty { }
        (Test-PendingReboot).RebootPending | Should -BeFalse
    }

    It 'is compliant with a recent patch and no pending reboot' {
        Mock -ModuleName ClientOps Get-HotFix { [PSCustomObject]@{ HotFixID = 'KB5048685'; InstalledOn = (Get-Date).AddDays(-10) } }
        Mock -ModuleName ClientOps Test-PendingReboot { [PSCustomObject]@{ RebootPending = $false; Reasons = '' } }
        $r = Get-PatchCompliance
        $r.Compliant | Should -BeTrue
        $r.LastHotFix | Should -Be 'KB5048685'
    }

    It 'is not compliant when the last patch is too old or a reboot is pending' {
        Mock -ModuleName ClientOps Get-HotFix { [PSCustomObject]@{ HotFixID = 'KB1'; InstalledOn = (Get-Date).AddDays(-60) } }
        Mock -ModuleName ClientOps Test-PendingReboot { [PSCustomObject]@{ RebootPending = $true; Reasons = 'CBS' } }
        $r = Get-PatchCompliance -MaxDays 35
        $r.Compliant | Should -BeFalse
        $r.Reason | Should -BeLike '*60 days*reboot pending (CBS)*'
    }
}

Describe 'Install-LocationPrinter' {
    BeforeAll {
        $root = Split-Path -Parent $PSScriptRoot
        $config = Join-Path $root 'config\printers.csv'
    }

    BeforeEach {
        Mock -ModuleName ClientOps Get-Printer { }
        Mock -ModuleName ClientOps Add-Printer { }
        Mock -ModuleName ClientOps Get-PrinterPort { }
        Mock -ModuleName ClientOps Add-PrinterPort { }
        Mock -ModuleName ClientOps Get-CimInstance { }
        Mock -ModuleName ClientOps Invoke-CimMethod { }
    }

    It 'connects the FollowMe queue and creates the direct printer with its TCP/IP port' {
        $r = @(Install-LocationPrinter -Location 'Aussenstelle-1' -ConfigPath $config)
        $r.Count | Should -Be 2
        ($r | Where-Object Type -eq 'FollowMe').Printer | Should -Be '\\print-srv02\FollowMe-Secure'
        Should -Invoke -ModuleName ClientOps Add-Printer -Times 1 -ParameterFilter { $ConnectionName -eq '\\print-srv02\FollowMe-Secure' }
        Should -Invoke -ModuleName ClientOps Add-PrinterPort -Times 1 -ParameterFilter { $PrinterHostAddress -eq '10.40.10.25' }
        Should -Invoke -ModuleName ClientOps Add-Printer -Times 1 -ParameterFilter { $Name -eq 'Empfang-MFP' -and $PortName -eq 'IP_10.40.10.25' }
    }

    It 'leaves existing printers unchanged (idempotent)' {
        Mock -ModuleName ClientOps Get-Printer { [PSCustomObject]@{ Name = '\\print-srv02\FollowMe-Secure' }; [PSCustomObject]@{ Name = 'Empfang-MFP' } }
        $r = @(Install-LocationPrinter -Location 'Aussenstelle-1' -ConfigPath $config)
        $r.Action | Should -Not -Contain 'Added'
        Should -Invoke -ModuleName ClientOps Add-Printer -Times 0
    }

    It 'changes nothing with -WhatIf' {
        $null = Install-LocationPrinter -Location 'Hauptstandort-Haus-A' -ConfigPath $config -WhatIf
        Should -Invoke -ModuleName ClientOps Add-Printer -Times 0
        Should -Invoke -ModuleName ClientOps Add-PrinterPort -Times 0
    }
}

Describe 'Get-HardwareLifecycle' {
    It 'classifies devices into Replace, Plan and OK' {
        $root = Split-Path -Parent $PSScriptRoot
        $r = Get-HardwareLifecycle -AssetPath (Join-Path $root 'config\assets.csv') -ReferenceDate ([datetime]'2026-12-01')
        ($r | Where-Object AssetTag -eq 'NB-1001').Status | Should -Be 'Replace'   # laptop 2021 + 4 years
        ($r | Where-Object AssetTag -eq 'PC-2001').Status | Should -Be 'Replace'   # desktop 2020 + 5 years
        ($r | Where-Object AssetTag -eq 'TC-3001').Status | Should -Be 'Replace'   # thin client 2019 + 7 years
        ($r | Where-Object AssetTag -eq 'PR-4001').Status | Should -Be 'Plan'      # printer end of life 2027-05-30
        ($r | Where-Object AssetTag -eq 'TC-3002').Status | Should -Be 'OK'
        ($r | Where-Object AssetTag -eq 'NB-1002').Status | Should -Be 'OK'
    }
}
