#Requires -Version 7.4

# Test sandbox. Dot-source it at the start of a test file's top-level BeforeAll, before dot-sourcing
# any script under test:
#
#     . (Join-Path $PSScriptRoot 'TestSandbox.ps1')
#     . (Join-Path $repoRoot 'SharedFunctions.ps1')
#     Assert-TestSandbox
#
# The scripts under test are loaded from the repository itself, so Pester's code coverage sees
# them. Every state file they would otherwise derive from $PSScriptRoot is pre-set to a path in
# $TestDrive instead (each script keeps a value set before it is dot-sourced):
#
#   $script:AppVersionCachePath    AppVersions.json      (AppConfig.ps1, Save-AppVersionCache)
#   $script:ConfigFilePath         intune-tenants.json   (TenantConfig.ps1)
#   $script:TenantDeploymentsPath  TenantDeployments.json (TenantDeployments.ps1)
#   $script:DetectionScriptRoot    packages\*\Detect-*.ps1 (Get-ScriptAppConfig)
#
# None of these files exists in the sandbox until a test writes it, so the version-cache overlay
# is skipped and FallbackVersion values stay at their deterministic seeds.

$repoRoot = Split-Path $PSScriptRoot -Parent
$workDir = Join-Path $TestDrive 'repo'
New-Item -ItemType Directory -Path $workDir -Force | Out-Null

$script:AppVersionCachePath = Join-Path $workDir 'AppVersions.json'
$script:ConfigFilePath = Join-Path $workDir 'intune-tenants.json'
$script:TenantDeploymentsPath = Join-Path $workDir 'TenantDeployments.json'
$script:DetectionScriptRoot = $workDir

# Fails the test file when a script under test replaced a sandboxed path with its repository
# default - which would mean reading or overwriting the real tenant configuration or version cache.
function Assert-TestSandbox {
    $sandboxed = [ordered]@{
        AppVersionCachePath   = $script:AppVersionCachePath
        ConfigFilePath        = $script:ConfigFilePath
        TenantDeploymentsPath = $script:TenantDeploymentsPath
        DetectionScriptRoot   = $script:DetectionScriptRoot
    }
    foreach ($name in $sandboxed.Keys) {
        $path = [string]$sandboxed[$name]
        if (-not $path.StartsWith($TestDrive, [System.StringComparison]::OrdinalIgnoreCase)) {
            throw "Test sandbox broken: `$script:$name points outside `$TestDrive ('$path')"
        }
    }
}
