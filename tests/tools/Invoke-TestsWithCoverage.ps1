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
if (-not (Get-Module Pester)) {
    Import-Module Pester -MinimumVersion 5.6
}

$coveredFiles = @(git -C $repoRoot ls-files -- '*.ps1' '*.psm1' |
    Where-Object { $_ -notlike 'tests/*' } |
    ForEach-Object { Join-Path $repoRoot $_ })
if ($LASTEXITCODE -ne 0 -or $coveredFiles.Count -eq 0) {
    throw "Could not list the tracked production scripts in $repoRoot"
}

New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$coberturaPath = Join-Path $OutputDirectory 'cobertura.xml'
$sonarPath = Join-Path $OutputDirectory 'sonar-coverage.xml'

$config = New-PesterConfiguration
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
