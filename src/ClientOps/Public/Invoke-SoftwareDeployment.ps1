function Invoke-SoftwareDeployment {
    <#
    .SYNOPSIS
        Installs all packages of a JSON manifest that are missing or outdated (idempotent).
    .DESCRIPTION
        Each package has a detection rule (DisplayName pattern + minimum version). Packages that are
        already installed in the required version are skipped, so the script can run at every logon
        or as a scheduled task without reinstalling anything.
    .EXAMPLE
        Invoke-SoftwareDeployment -ManifestPath .\config\packages.json -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string] $ManifestPath,
        [string] $PackageRoot
    )

    $manifest = Get-Content -Path $ManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
    if (-not $PackageRoot) { $PackageRoot = $manifest.packageRoot }

    foreach ($pkg in $manifest.packages) {
        $installed = @(Get-InstalledSoftware -Name $pkg.detection.displayName) | Select-Object -First 1
        $required = [version]$pkg.version

        if ($installed -and $installed.Version -and ([version]$installed.Version -ge $required)) {
            Write-OpsLog -Message "$($pkg.name) $($installed.Version) is compliant (required $required)"
            [PSCustomObject]@{ Package = $pkg.name; Action = 'Skipped'; Installed = $installed.Version; Result = 'Compliant' }
            continue
        }

        $action = if ($installed) { 'Update' } else { 'Install' }
        $path = Join-Path $PackageRoot $pkg.file
        if ($PSCmdlet.ShouldProcess($pkg.name, $action)) {
            $res = Install-SoftwarePackage -Path $path -Arguments $pkg.arguments -Confirm:$false
            [PSCustomObject]@{ Package = $pkg.name; Action = $action; Installed = $installed.Version; Result = $res.Result }
        }
        else {
            [PSCustomObject]@{ Package = $pkg.name; Action = $action; Installed = $installed.Version; Result = 'WhatIf' }
        }
    }
}
