function Get-PatchCompliance {
    <#
    .SYNOPSIS
        Patch status of a client: last installed update, days since, pending reboot, compliance.
    .DESCRIPTION
        A client is compliant if an update was installed within -MaxDays (default 35 = one Patch
        Tuesday cycle plus a buffer) and no restart is pending.
    .EXAMPLE
        Get-PatchCompliance -MaxDays 35
    #>
    [CmdletBinding()]
    param(
        [int] $MaxDays = 35
    )

    $hotfixes = @(Get-HotFix -ErrorAction SilentlyContinue | Where-Object { $_.InstalledOn })
    $last = $hotfixes | Sort-Object -Property InstalledOn -Descending | Select-Object -First 1
    $reboot = Test-PendingReboot

    if ($last) {
        $days = [int]((Get-Date) - [datetime]$last.InstalledOn).TotalDays
    }
    else {
        $days = $null
    }
    $compliant = ($null -ne $days) -and ($days -le $MaxDays) -and -not $reboot.RebootPending

    $reason = @()
    if ($null -eq $days) { $reason += 'no update history' }
    elseif ($days -gt $MaxDays) { $reason += "last update $days days ago" }
    if ($reboot.RebootPending) { $reason += "reboot pending ($($reboot.Reasons))" }

    [PSCustomObject]@{
        ComputerName      = $env:COMPUTERNAME
        LastHotFix        = if ($last) { $last.HotFixID } else { $null }
        LastInstalledOn   = if ($last) { [datetime]$last.InstalledOn } else { $null }
        DaysSinceLastPatch = $days
        RebootPending     = $reboot.RebootPending
        Compliant         = $compliant
        Reason            = $reason -join '; '
    }
}
