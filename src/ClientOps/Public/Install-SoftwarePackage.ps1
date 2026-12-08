function Install-SoftwarePackage {
    <#
    .SYNOPSIS
        Silent installation of an MSI or EXE package with logging and exit-code handling.
    .DESCRIPTION
        Exit codes are translated into a clear result:
          0          Success
          3010/1641  SuccessRebootRequired
          1618       another installation is running -> retried after a wait
          other      Failed
    .EXAMPLE
        Install-SoftwarePackage -Path \\srv\pkg\7zip\7z2409-x64.msi
    .EXAMPLE
        Install-SoftwarePackage -Path \\srv\pkg\Reader\setup.exe -Arguments '/sAll /rs /msi EULA_ACCEPT=YES'
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string] $Path,
        [string] $Arguments = '',
        [int] $MaxRetries = 3,
        [int] $RetryDelaySeconds = 60
    )

    $name = [System.IO.Path]::GetFileName($Path)
    $extension = [System.IO.Path]::GetExtension($Path).ToLowerInvariant()

    if ($extension -eq '.msi') {
        $logDir = Join-Path ([System.IO.Path]::GetTempPath()) 'ClientOps'
        $msiLog = Join-Path $logDir ("{0}.msi.log" -f [System.IO.Path]::GetFileNameWithoutExtension($Path))
        $file = 'msiexec.exe'
        $argList = ('/i "{0}" /qn /norestart /l*v "{1}" {2}' -f $Path, $msiLog, $Arguments).Trim()
    }
    elseif ($extension -eq '.exe') {
        $file = $Path
        $argList = $Arguments
    }
    else {
        throw "Unsupported package type '$extension' (only .msi and .exe)."
    }

    if (-not $PSCmdlet.ShouldProcess($name, 'Install')) {
        return
    }

    $attempt = 0
    do {
        $attempt++
        Write-OpsLog -Message "Installing $name (attempt $attempt): $file $argList"
        $startArgs = @{ FilePath = $file; Wait = $true; PassThru = $true; NoNewWindow = $true }
        if ($argList) { $startArgs.ArgumentList = $argList }
        $process = Start-Process @startArgs
        $code = $process.ExitCode

        if ($code -eq 1618 -and $attempt -lt $MaxRetries) {
            Write-OpsLog -Level WARN -Message "$name : another installation is running (1618), waiting $RetryDelaySeconds s"
            Start-Sleep -Seconds $RetryDelaySeconds
        }
    } while ($code -eq 1618 -and $attempt -lt $MaxRetries)

    $result = switch ($code) {
        0       { 'Success' }
        3010    { 'SuccessRebootRequired' }
        1641    { 'SuccessRebootRequired' }
        default { 'Failed' }
    }
    $level = if ($result -eq 'Failed') { 'ERROR' } else { 'INFO' }
    Write-OpsLog -Level $level -Message "$name finished with exit code $code ($result)"

    [PSCustomObject]@{
        Package  = $name
        ExitCode = $code
        Result   = $result
        Attempts = $attempt
    }
}
