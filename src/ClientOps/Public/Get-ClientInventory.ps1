function Get-ClientInventory {
    <#
    .SYNOPSIS
        Collects hardware and OS inventory of one or more Windows clients via CIM.
    .DESCRIPTION
        Returns one object per client (model, serial number, OS build, RAM, free disk space, last boot).
        Unreachable clients are returned with Status 'Offline' instead of stopping the run,
        so the report covers the whole fleet.
    .EXAMPLE
        Get-ClientInventory -ComputerName PC001, PC002 | Export-Csv inventory.csv -NoTypeInformation -Encoding UTF8
    #>
    [CmdletBinding()]
    param(
        [Parameter(ValueFromPipeline, ValueFromPipelineByPropertyName)]
        [Alias('Name')]
        [string[]] $ComputerName = $env:COMPUTERNAME
    )

    process {
        foreach ($computer in $ComputerName) {
            try {
                $cs   = Get-CimInstance -ClassName Win32_ComputerSystem -ComputerName $computer -ErrorAction Stop
                $os   = Get-CimInstance -ClassName Win32_OperatingSystem -ComputerName $computer -ErrorAction Stop
                $bios = Get-CimInstance -ClassName Win32_BIOS -ComputerName $computer -ErrorAction Stop
                $disk = Get-CimInstance -ClassName Win32_LogicalDisk -ComputerName $computer -Filter "DeviceID='C:'" -ErrorAction Stop

                [PSCustomObject]@{
                    ComputerName = $computer
                    Status       = 'Online'
                    Manufacturer = $cs.Manufacturer
                    Model        = $cs.Model
                    SerialNumber = $bios.SerialNumber
                    OS           = $os.Caption
                    OSBuild      = $os.BuildNumber
                    RamGB        = [math]::Round($cs.TotalPhysicalMemory / 1GB, 1)
                    DiskFreeGB   = [math]::Round($disk.FreeSpace / 1GB, 1)
                    DiskFreePct  = [math]::Round(100 * $disk.FreeSpace / $disk.Size, 0)
                    LastBoot     = $os.LastBootUpTime
                    CollectedAt  = Get-Date
                }
            }
            catch {
                Write-OpsLog -Level WARN -Message "Inventory failed for ${computer}: $($_.Exception.Message)"
                [PSCustomObject]@{
                    ComputerName = $computer
                    Status       = 'Offline'
                    Manufacturer = $null; Model = $null; SerialNumber = $null; OS = $null; OSBuild = $null
                    RamGB = $null; DiskFreeGB = $null; DiskFreePct = $null; LastBoot = $null
                    CollectedAt  = Get-Date
                }
            }
        }
    }
}
