# GeoGebra Version Detection Script
# Detects the installed GeoGebra Classic 6 version from the MSI's uninstall registry entry.
# Exits 0 (with output) only when exactly the required version is installed; exits 1 when
# GeoGebra is missing, older or newer.
#
# The MSI keeps one product code across releases and GeoGebra.exe's version resource does not
# change either (6.0.570 for years), so neither a product-code rule nor a file-version rule can
# tell releases apart. The uninstall entry's DisplayVersion is the MSI's ProductVersion - the
# value the deploy takes the app version from, so the two agree by construction.
#
# Do not read the version out of the installation folder: this script used to parse
# "latestVersion" from resources\app\html\*.html, and 6.0.940 packs those files into
# resources\app.asar - every device then reported a working install as failed.
#
# The functions below use inline parameter lists on purpose: the script-level parameter block
# must stay the only one in this file. Deploy-ToIntune.ps1 replaces it with a literal assignment
# of the version, and the tests check that none is left in the uploaded rule.

param(
    [string]$RequiredVersion
)

# A dotted version with missing parts filled with 0, so "6.0.940" and "6.0.940.0" compare equal
# (System.Version counts a missing part as -1). $null when the text is not a version.
function ConvertTo-GeoGebraVersion([string]$Text) {
    # A single number ("6") is not a System.Version
    if ($Text -match '^\d+$') { $Text = "$Text.0" }

    $parsed = $null
    if (-not [version]::TryParse($Text, [ref]$parsed)) { return $null }

    return New-Object System.Version @(
        $parsed.Major,
        $parsed.Minor,
        [Math]::Max($parsed.Build, 0),
        [Math]::Max($parsed.Revision, 0)
    )
}

# Name and version of every entry under the machine-wide Uninstall keys. Both registry views are
# opened explicitly: the installer is 32-bit (its entry is under WOW6432Node), and this way the
# answer does not depend on the bitness of the host that runs the script. (On 32-bit Windows
# both views are the same key; an entry listed twice does not change the verdict.)
function Get-GeoGebraUninstallEntry {
    $entries = New-Object System.Collections.Generic.List[object]

    foreach ($view in @([Microsoft.Win32.RegistryView]::Registry64, [Microsoft.Win32.RegistryView]::Registry32)) {
        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $view)
        $uninstall = $baseKey.OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall')
        if ($uninstall) {
            foreach ($name in $uninstall.GetSubKeyNames()) {
                $key = $uninstall.OpenSubKey($name)
                if ($key) {
                    $entries.Add([pscustomobject]@{
                        DisplayName    = [string]$key.GetValue('DisplayName')
                        DisplayVersion = [string]$key.GetValue('DisplayVersion')
                    })
                    $key.Close()
                }
            }
            $uninstall.Close()
        }
        $baseKey.Close()
    }

    return $entries.ToArray()
}

# The verdict for a device with these uninstall entries: Detected only when the installed
# GeoGebra Classic is exactly the required version. Message is the line Intune logs.
function Get-GeoGebraDetectionResult([string]$Required, [object[]]$Entries) {
    $requiredVer = ConvertTo-GeoGebraVersion $Required
    if (-not $requiredVer) {
        return [pscustomobject]@{ Detected = $false; Message = "RequiredVersion '$Required' is not a version number" }
    }

    # "GeoGebra Classic" is the MSI's ProductName; the prefix match also accepts a suffixed
    # name, and taking the highest version keeps a parallel GeoGebra Classic 5 from shadowing
    # the Classic 6 entry.
    $installedVer = $null
    foreach ($entry in $Entries) {
        if ("$($entry.DisplayName)" -like 'GeoGebra Classic*') {
            $candidate = ConvertTo-GeoGebraVersion "$($entry.DisplayVersion)"
            if ($candidate -and (-not $installedVer -or $candidate -gt $installedVer)) {
                $installedVer = $candidate
            }
        }
    }

    if (-not $installedVer) {
        # No uninstall entry with a version: GeoGebra is not installed
        return [pscustomobject]@{ Detected = $false; Message = "GeoGebra not found" }
    }
    if ($installedVer -gt $requiredVer) {
        return [pscustomobject]@{ Detected = $false; Message = "GeoGebra $installedVer is newer than required $Required" }
    }
    if ($installedVer -lt $requiredVer) {
        return [pscustomobject]@{ Detected = $false; Message = "GeoGebra $installedVer is older than required $Required" }
    }
    return [pscustomobject]@{ Detected = $true; Message = "GeoGebra $installedVer matches required version $Required" }
}

# Dot-sourced by the tests: only the functions are wanted.
if ($MyInvocation.InvocationName -eq '.') { return }

# From here on this is the Intune detection rule. Deploy-ToIntune.ps1 replaces the param block
# above with a literal assignment. A script uploaded by hand arrives without it - and a
# *mandatory* parameter would then make PowerShell prompt for input, so the Intune agent waits
# for its 60-minute script timeout and every other app on the device queues behind it. Fail
# fast instead.
if ([string]::IsNullOrWhiteSpace($RequiredVersion)) {
    Write-Output "RequiredVersion was not injected - deploy this script through Deploy-ToIntune.ps1"
    exit 1
}

try {
    $result = Get-GeoGebraDetectionResult -Required $RequiredVersion -Entries @(Get-GeoGebraUninstallEntry)
}
catch {
    Write-Output "Error detecting GeoGebra: $_"
    exit 1
}

if ($result.Detected) {
    # Intune counts the app as installed only for exit code 0 together with output on STDOUT
    Write-Output $result.Message
    exit 0
}

Write-Output $result.Message
exit 1
