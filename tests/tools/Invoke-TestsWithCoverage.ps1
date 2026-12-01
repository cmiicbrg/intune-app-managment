#Requires -Version 7.4

<#
.SYNOPSIS
    Runs the Pester suite with code coverage and writes the report SonarQube Cloud imports.

.DESCRIPTION
    The same run CI performs (pwsh-validate.yml): every test except the LocalOnly ones, with code
    coverage over the production scripts tracked in git (git-ignored local folders are not part of
    the analysis, and tests/ is Sonar's test scope, not measured code).

    Writes cobertura.xml (Pester) and sonar-coverage.xml (Sonar generic format) to
    -OutputDirectory. Keep that directory outside the checkout: CI fails when the test run leaves
    any file in the checkout. Exits 1 when a test fails.

    Requires Pester 5.6 or later (Cobertura output); CI imports the pinned version first.

.EXAMPLE
    ./tests/tools/Invoke-TestsWithCoverage.ps1 -OutputDirectory $env:TEMP/coverage
#>
param(
    [string]$OutputDirectory = (Join-Path ([System.IO.Path]::GetTempPath()) 'intune-app-coverage'),

    [ValidateSet('None', 'Normal', 'Detailed', 'Diagnostic')]
    [string]$Verbosity = 'Normal'
)

$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent

# A Pester already loaded in the session is what Invoke-Pester runs, so it must meet the minimum
# itself. Importing a newer one next to it would leave two versions loaded, and which one runs
# would depend on import order (Windows ships Pester 3.4.0 alongside any installed version).
$minimumPester = [version]'5.6'
$loadedPester = @(Get-Module Pester)
$outdatedPester = @($loadedPester | Where-Object { $_.Version -lt $minimumPester })
if ($outdatedPester.Count -gt 0) {
    throw "Pester $($outdatedPester.Version -join ', ') is loaded, but Cobertura coverage needs Pester $minimumPester or later. " +
          "Run in a new session, or: Remove-Module Pester; Import-Module Pester -MinimumVersion $minimumPester"
}
if ($loadedPester.Count -eq 0) {
    Import-Module Pester -MinimumVersion $minimumPester
}

$coveredFiles = @(git -C $repoRoot ls-files -- '*.ps1' '*.psm1' |
    Where-Object { $_ -notlike 'tests/*' } |
    ForEach-Object { Join-Path $repoRoot $_ })
if ($LASTEXITCODE -ne 0 -or $coveredFiles.Count -eq 0) {
    throw "Could not list the tracked production scripts in $repoRoot"
}

# Resolved once against the PowerShell location: Pester and .NET would each resolve a relative
# path on their own (the PowerShell location vs. the process directory, which Set-Location does
# not change), and the two reports would land in different folders
$OutputDirectory = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDirectory)
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$coberturaPath = Join-Path $OutputDirectory 'cobertura.xml'
$sonarPath = Join-Path $OutputDirectory 'sonar-coverage.xml'

$config = New-PesterConfiguration
# The report's file paths are relative to this root. Pester's default (Run.RepoRoot) is found
# once per session, so after Set-Location into another checkout it still names the first one.
if ($config.CodeCoverage.PSObject.Properties['ReportRoot']) {
    $config.CodeCoverage.ReportRoot = $repoRoot
}
elseif ($config.Run.PSObject.Properties['RepoRoot']) {
    $config.Run.RepoRoot = $repoRoot
}
$config.Run.Path = Join-Path $repoRoot 'tests'
$config.Run.PassThru = $true
$config.Filter.ExcludeTag = 'LocalOnly'
$config.Output.Verbosity = $Verbosity
$config.CodeCoverage.Enabled = $true
$config.CodeCoverage.Path = $coveredFiles
$config.CodeCoverage.OutputFormat = 'Cobertura'
$config.CodeCoverage.OutputPath = $coberturaPath

$result = Invoke-Pester -Configuration $config

& (Join-Path $PSScriptRoot 'ConvertTo-SonarGenericCoverage.ps1') -CoberturaPath $coberturaPath -OutputPath $sonarPath -RepositoryRoot $repoRoot

if ($result.Result -ne 'Passed') {
    Write-Host "Pester run $($result.Result): $($result.FailedCount) failed, $($result.FailedContainersCount) container(s) failed" -ForegroundColor Red
    exit 1
}
