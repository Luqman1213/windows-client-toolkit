function Test-PendingReboot {
    <#
    .SYNOPSIS
        Checks whether a Windows client is waiting for a restart.
    .DESCRIPTION
        Evaluates the usual indicators: Component Based Servicing, Windows Update and pending file
        rename operations. Returns the result and the reasons, useful before deploying patches or software.
    #>
    [CmdletBinding()]
    param()

    $reasons = @()
    if (Test-Path -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Component Based Servicing\RebootPending') {
        $reasons += 'CBS'
    }
    if (Test-Path -Path 'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\WindowsUpdate\Auto Update\RebootRequired') {
        $reasons += 'WindowsUpdate'
    }
    $pfro = Get-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\Session Manager' `
        -Name 'PendingFileRenameOperations' -ErrorAction SilentlyContinue
    if ($pfro -and $pfro.PendingFileRenameOperations) {
        $reasons += 'PendingFileRename'
    }

    [PSCustomObject]@{
        ComputerName  = $env:COMPUTERNAME
        RebootPending = $reasons.Count -gt 0
        Reasons       = $reasons -join ', '
    }
}
