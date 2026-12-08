<#
.SYNOPSIS
    Daily client check, e.g. as a scheduled task or startup script via GPO.
.DESCRIPTION
    Runs the software deployment from the manifest, checks patch compliance and writes
    one CSV line per client to a central share, so non-compliant clients are visible in one report.
.EXAMPLE
    .\Invoke-DailyClientCheck.ps1 -ManifestPath \\deploy-srv\Config\packages.json -ReportShare \\deploy-srv\Reports
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)] [string] $ManifestPath,
    [Parameter(Mandatory)] [string] $ReportShare
)

Import-Module (Join-Path $PSScriptRoot '..\src\ClientOps\ClientOps.psd1') -Force

$deployment = @(Invoke-SoftwareDeployment -ManifestPath $ManifestPath)
$patch = Get-PatchCompliance
$inventory = Get-ClientInventory

$report = [PSCustomObject]@{
    Date              = Get-Date -Format 'yyyy-MM-dd HH:mm'
    ComputerName      = $env:COMPUTERNAME
    Model             = $inventory.Model
    OSBuild           = $inventory.OSBuild
    DiskFreePct       = $inventory.DiskFreePct
    PatchCompliant    = $patch.Compliant
    PatchReason       = $patch.Reason
    SoftwareInstalled = ($deployment | Where-Object Action -ne 'Skipped').Count
    SoftwareFailed    = ($deployment | Where-Object Result -eq 'Failed').Count
}

$file = Join-Path $ReportShare ("ClientCheck_{0}.csv" -f (Get-Date -Format 'yyyy-MM-dd'))
if ($PSCmdlet.ShouldProcess($file, 'Append report line')) {
    $report | Export-Csv -Path $file -Append -NoTypeInformation -Delimiter ';' -Encoding UTF8
}
$report
