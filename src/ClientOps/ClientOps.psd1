@{
    RootModule        = 'ClientOps.psm1'
    ModuleVersion     = '1.0.0'
    GUID              = '6f1c2b0e-8a4d-4c55-9a3e-2f7d5b9c1e42'
    Author            = 'Muhammad Luqman'
    Description       = 'Windows client and peripheral management: inventory, software deployment, printer rollout, patch compliance, hardware lifecycle.'
    PowerShellVersion = '5.1'
    FunctionsToExport = @(
        'Get-ClientInventory',
        'Get-InstalledSoftware',
        'Install-SoftwarePackage',
        'Invoke-SoftwareDeployment',
        'Test-PendingReboot',
        'Get-PatchCompliance',
        'Install-LocationPrinter',
        'Get-HardwareLifecycle'
    )
    CmdletsToExport   = @()
    VariablesToExport = @()
    AliasesToExport   = @()
}
