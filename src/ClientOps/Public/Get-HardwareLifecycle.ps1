function Get-HardwareLifecycle {
    <#
    .SYNOPSIS
        Evaluates the asset list and plans hardware replacement (lifecycle management).
    .DESCRIPTION
        Lifetime per device type (years): Laptop 4, Desktop 5, ThinClient 7, Printer 6.
        Status:
          Replace  - lifetime reached
          Plan     - lifetime reached within the next -PlanningMonths (budget / order planning)
          OK       - in service
    .EXAMPLE
        Get-HardwareLifecycle -AssetPath .\config\assets.csv | Where-Object Status -ne 'OK'
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $AssetPath,
        [int] $PlanningMonths = 12,
        [datetime] $ReferenceDate = (Get-Date),
        [hashtable] $LifetimeYears = @{ Laptop = 4; Desktop = 5; ThinClient = 7; Printer = 6 }
    )

    foreach ($asset in (Import-Csv -Path $AssetPath -Delimiter ';')) {
        $purchase = [datetime]::ParseExact($asset.PurchaseDate, 'yyyy-MM-dd', [Globalization.CultureInfo]::InvariantCulture)
        $years = $LifetimeYears[$asset.Type]
        if (-not $years) {
            Write-OpsLog -Level WARN -Message "Unknown device type '$($asset.Type)' for $($asset.AssetTag)"
            continue
        }
        $endOfLife = $purchase.AddYears($years)
        $status = if ($endOfLife -le $ReferenceDate) { 'Replace' }
                  elseif ($endOfLife -le $ReferenceDate.AddMonths($PlanningMonths)) { 'Plan' }
                  else { 'OK' }

        [PSCustomObject]@{
            AssetTag  = $asset.AssetTag
            Type      = $asset.Type
            Model     = $asset.Model
            Location  = $asset.Location
            AgeYears  = [math]::Round(($ReferenceDate - $purchase).TotalDays / 365.25, 1)
            EndOfLife = $endOfLife.ToString('yyyy-MM-dd')
            Status    = $status
        }
    }
}
