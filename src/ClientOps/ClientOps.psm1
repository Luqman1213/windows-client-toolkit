#Requires -Version 5.1
# ClientOps - Windows client and peripheral management toolkit

$private = Get-ChildItem -Path (Join-Path $PSScriptRoot 'Private') -Filter '*.ps1' -ErrorAction SilentlyContinue
$public  = Get-ChildItem -Path (Join-Path $PSScriptRoot 'Public')  -Filter '*.ps1' -ErrorAction SilentlyContinue

foreach ($file in @($private) + @($public)) {
    . $file.FullName
}

Export-ModuleMember -Function $public.BaseName
