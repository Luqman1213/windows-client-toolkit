function Get-InstalledSoftware {
    <#
    .SYNOPSIS
        Lists installed software from the uninstall registry keys (64-bit and 32-bit).
    .DESCRIPTION
        Used as detection rule for software deployment: faster and safer than Win32_Product,
        which triggers an MSI consistency check on every package.
    .EXAMPLE
        Get-InstalledSoftware -Name '7-Zip*'
    #>
    [CmdletBinding()]
    param(
        [string] $Name = '*'
    )

    $paths = @(
        'HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )

    foreach ($path in $paths) {
        Get-ItemProperty -Path $path -ErrorAction SilentlyContinue |
            Where-Object { $_.DisplayName -and $_.DisplayName -like $Name } |
            ForEach-Object {
                [PSCustomObject]@{
                    Name      = $_.DisplayName
                    Version   = $_.DisplayVersion
                    Publisher = $_.Publisher
                    Is32Bit   = $path -like '*WOW6432Node*'
                }
            }
    }
}
