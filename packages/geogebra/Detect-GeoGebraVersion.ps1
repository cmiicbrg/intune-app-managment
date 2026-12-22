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

param(
    [string]$RequiredVersion
)

# Deploy-ToIntune.ps1 replaces the param block above with a literal assignment. A script uploaded
# by hand arrives without it - and a *mandatory* parameter would then make PowerShell prompt for
# input, so the Intune agent waits for its 60-minute script timeout and every other app on the
# device queues behind it. Fail fast instead.
if ([string]::IsNullOrWhiteSpace($RequiredVersion)) {
    Write-Output "RequiredVersion was not injected - deploy this script through Deploy-ToIntune.ps1"
    exit 1
}

# A dotted version with missing parts filled with 0, so "6.0.940" and "6.0.940.0" compare equal
# (System.Version counts a missing part as -1). $null when the text is not a version.
# (Inline parameter list on purpose: the script-level parameter block above must stay the only
# one in this file - the deploy replaces it with the version, and the tests check it is gone.)
function ConvertTo-ComparableVersion([string]$Text) {
    $parsed = $null
    if (-not [version]::TryParse($Text, [ref]$parsed)) {
        # A single number ("6") is not a System.Version
        if ($Text -notmatch '^\d+$') { return $null }
        $parsed = [version]"$Text.0"
    }
    return New-Object System.Version @(
        $parsed.Major,
        $parsed.Minor,
        [Math]::Max($parsed.Build, 0),
        [Math]::Max($parsed.Revision, 0)
    )
}

try {
    $requiredVer = ConvertTo-ComparableVersion $RequiredVersion
    if (-not $requiredVer) {
        Write-Output "RequiredVersion '$RequiredVersion' is not a version number"
        exit 1
    }

    # Both registry views, opened explicitly: the installer is 32-bit (its entry is under
    # WOW6432Node), and this works whether the agent runs the script as a 32- or 64-bit process.
    $installedVer = $null
    $views = @([Microsoft.Win32.RegistryView]::Registry64, [Microsoft.Win32.RegistryView]::Registry32)
    foreach ($view in $views) {
        $baseKey = [Microsoft.Win32.RegistryKey]::OpenBaseKey([Microsoft.Win32.RegistryHive]::LocalMachine, $view)
        $uninstall = $baseKey.OpenSubKey('SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall')
        if ($uninstall) {
            foreach ($name in $uninstall.GetSubKeyNames()) {
                $entry = $uninstall.OpenSubKey($name)
                if (-not $entry) { continue }

                # "GeoGebra Classic" is the MSI's ProductName; the prefix match also accepts a
                # suffixed name, and taking the highest version below keeps a parallel GeoGebra
                # Classic 5 from shadowing the Classic 6 entry.
                if ([string]$entry.GetValue('DisplayName') -like 'GeoGebra Classic*') {
                    $candidate = ConvertTo-ComparableVersion ([string]$entry.GetValue('DisplayVersion'))
                    if ($candidate -and (-not $installedVer -or $candidate -gt $installedVer)) {
                        $installedVer = $candidate
                    }
                }
                $entry.Close()
            }
            $uninstall.Close()
        }
        $baseKey.Close()
    }

    if (-not $installedVer) {
        # GeoGebra not installed (no uninstall entry with a version)
        Write-Output "GeoGebra not found"
        exit 1
    }

    if ($installedVer -gt $requiredVer) {
        Write-Output "GeoGebra $installedVer is newer than required $RequiredVersion"
        exit 1
    } elseif ($installedVer -eq $requiredVer) {
        Write-Output "GeoGebra $installedVer matches required version $RequiredVersion"
        exit 0
    } else {
        Write-Output "GeoGebra $installedVer is older than required $RequiredVersion"
        exit 1
    }
}
catch {
    Write-Output "Error detecting GeoGebra: $_"
    exit 1
}
