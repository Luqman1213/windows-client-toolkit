function Install-LocationPrinter {
    <#
    .SYNOPSIS
        Connects the printers defined for a location (FollowMe queue and direct printers).
    .DESCRIPTION
        Reads config\printers.csv and, for the given location:
          - FollowMe: connects the shared pull-printing queue from the print server
          - Direct:   creates a TCP/IP port and a local printer with the given driver
        Existing printers are left unchanged (idempotent). The printer marked Default=Yes becomes
        the default printer. Supports -WhatIf.
    .EXAMPLE
        Install-LocationPrinter -Location 'Winterthur-Haus-A' -ConfigPath .\config\printers.csv -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string] $Location,
        [Parameter(Mandatory)] [string] $ConfigPath
    )

    $rows = @(Import-Csv -Path $ConfigPath -Delimiter ';' | Where-Object { $_.Location -eq $Location })
    if ($rows.Count -eq 0) {
        Write-OpsLog -Level WARN -Message "No printers configured for location '$Location'"
        return
    }

    $existing = @(Get-Printer -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name)

    foreach ($row in $rows) {
        $target = if ($row.Type -eq 'FollowMe') { "\\$($row.Server)\$($row.PrinterName)" } else { $row.PrinterName }
        $action = 'Skipped'

        if ($existing -contains $target) {
            Write-OpsLog -Message "Printer $target already present"
        }
        elseif ($PSCmdlet.ShouldProcess($target, "Add printer ($($row.Type))")) {
            if ($row.Type -eq 'FollowMe') {
                Add-Printer -ConnectionName $target -ErrorAction Stop
            }
            elseif ($row.Type -eq 'Direct') {
                $port = "IP_$($row.Address)"
                if (-not (Get-PrinterPort -Name $port -ErrorAction SilentlyContinue)) {
                    Add-PrinterPort -Name $port -PrinterHostAddress $row.Address -ErrorAction Stop
                }
                Add-Printer -Name $row.PrinterName -DriverName $row.Driver -PortName $port -ErrorAction Stop
            }
            else {
                throw "Unknown printer type '$($row.Type)' for $($row.PrinterName)"
            }
            $action = 'Added'
            Write-OpsLog -Message "Printer $target added ($($row.Type))"
        }
        else {
            $action = 'WhatIf'
        }

        if ($row.Default -eq 'Yes' -and $action -ne 'WhatIf') {
            $escaped = $target.Replace('\', '\\')
            $cim = Get-CimInstance -ClassName Win32_Printer -Filter "Name='$escaped'" -ErrorAction SilentlyContinue
            if ($cim) { Invoke-CimMethod -InputObject $cim -MethodName SetDefaultPrinter | Out-Null }
        }

        [PSCustomObject]@{ Location = $Location; Printer = $target; Type = $row.Type; Action = $action; Default = $row.Default -eq 'Yes' }
    }
}
