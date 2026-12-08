function Write-OpsLog {
    <#
    .SYNOPSIS
        Writes a timestamped line to the toolkit log (and to the verbose stream).
    .NOTES
        Log folder defaults to %ProgramData%\ClientOps\Logs, so logs are found in the same place on every client.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string] $Message,
        [ValidateSet('INFO', 'WARN', 'ERROR')] [string] $Level = 'INFO',
        [string] $LogPath = $script:LogPath
    )

    if (-not $LogPath) {
        $base = if ($env:ProgramData) { $env:ProgramData } else { [System.IO.Path]::GetTempPath() }
        $LogPath = Join-Path $base 'ClientOps\Logs\ClientOps.log'
    }
    $line = '{0} [{1}] {2} {3}' -f (Get-Date -Format 'yyyy-MM-dd HH:mm:ss'), $Level, $env:COMPUTERNAME, $Message
    Write-Verbose $line
    try {
        $dir = Split-Path -Path $LogPath -Parent
        if (-not (Test-Path -Path $dir)) { New-Item -Path $dir -ItemType Directory -Force | Out-Null }
        Add-Content -Path $LogPath -Value $line -Encoding UTF8
    }
    catch {
        Write-Warning "Could not write log: $($_.Exception.Message)"
    }
}
