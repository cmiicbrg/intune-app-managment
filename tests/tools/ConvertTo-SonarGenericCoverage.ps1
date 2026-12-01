#Requires -Version 7.4

<#
.SYNOPSIS
    Converts a Pester Cobertura coverage report into SonarQube's generic coverage format.

.DESCRIPTION
    SonarQube Cloud has no PowerShell-specific coverage importer; its generic format
    (sonar.coverageReportPaths) works for every language. Each Cobertura <class> is one file and
    its <lines/line> entries become <lineToCover> entries, covered when hits > 0.

    Pester writes class filenames relative to the report's <sources> root - the common folder of
    the covered files, not necessarily the repository root - so each filename is resolved against
    that root and then made relative to -RepositoryRoot, with forward slashes, the form Sonar
    resolves against the project base directory. Files outside the repository are skipped.
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$CoberturaPath,

    [Parameter(Mandatory = $true)]
    [string]$OutputPath,

    [Parameter(Mandatory = $true)]
    [string]$RepositoryRoot
)

$ErrorActionPreference = 'Stop'

# Relative arguments mean the PowerShell location, never the process directory that .NET path
# APIs use (Set-Location does not change it)
$CoberturaPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($CoberturaPath)
$OutputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
$RepositoryRoot = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($RepositoryRoot)

$report = [xml](Get-Content -LiteralPath $CoberturaPath -Raw)
$root = [System.IO.Path]::GetFullPath($RepositoryRoot)
$sources = @($report.SelectNodes('/coverage/sources/source') | ForEach-Object { $_.InnerText.Trim() } | Where-Object { $_ })

# The source root under which a class filename exists; the first one when none does (the
# filename is then still made repository-relative, and Sonar reports it if it does not match)
function Resolve-CoberturaFile {
    param([string]$Filename)

    if ([System.IO.Path]::IsPathRooted($Filename)) {
        return [System.IO.Path]::GetFullPath($Filename)
    }
    foreach ($source in $sources) {
        $candidate = [System.IO.Path]::GetFullPath((Join-Path $source $Filename))
        if (Test-Path -LiteralPath $candidate) {
            return $candidate
        }
    }
    $base = if ($sources.Count -gt 0) { $sources[0] } else { $root }
    return [System.IO.Path]::GetFullPath((Join-Path $base $Filename))
}

# Repository-relative path => line number => covered. Sorted, so the output is deterministic.
$files = [System.Collections.Generic.SortedDictionary[string, object]]::new([System.StringComparer]::Ordinal)
foreach ($class in $report.SelectNodes('//class')) {
    $fullPath = Resolve-CoberturaFile -Filename $class.GetAttribute('filename')
    $relativePath = [System.IO.Path]::GetRelativePath($root, $fullPath)
    if ([System.IO.Path]::IsPathRooted($relativePath) -or $relativePath -eq '..' -or $relativePath.StartsWith("..$([System.IO.Path]::DirectorySeparatorChar)")) {
        Write-Warning "Skipping coverage for a file outside the repository: $fullPath"
        continue
    }
    $relativePath = $relativePath -replace '\\', '/'

    if (-not $files.ContainsKey($relativePath)) {
        $files[$relativePath] = [System.Collections.Generic.SortedDictionary[int, bool]]::new()
    }
    $lines = $files[$relativePath]
    foreach ($line in $class.SelectNodes('lines/line')) {
        $number = [int]$line.GetAttribute('number')
        $covered = [int]$line.GetAttribute('hits') -gt 0
        $lines[$number] = $covered -or ($lines.ContainsKey($number) -and $lines[$number])
    }
}

# Every file skipped means the report root and -RepositoryRoot disagree; an empty report would
# silently show the whole project as uncovered
if ($files.Count -eq 0) {
    throw "No coverage entry in '$CoberturaPath' maps to a file in '$root' - check the report's <sources> root"
}

$outputDirectory = Split-Path -Parent ([System.IO.Path]::GetFullPath($OutputPath))
New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null

$settings = [System.Xml.XmlWriterSettings]::new()
$settings.Indent = $true
$settings.Encoding = [System.Text.UTF8Encoding]::new($false)
$writer = [System.Xml.XmlWriter]::Create([System.IO.Path]::GetFullPath($OutputPath), $settings)
try {
    $writer.WriteStartElement('coverage')
    $writer.WriteAttributeString('version', '1')
    foreach ($path in $files.Keys) {
        $writer.WriteStartElement('file')
        $writer.WriteAttributeString('path', $path)
        foreach ($entry in $files[$path].GetEnumerator()) {
            $writer.WriteStartElement('lineToCover')
            $writer.WriteAttributeString('lineNumber', [string]$entry.Key)
            $writer.WriteAttributeString('covered', $(if ($entry.Value) { 'true' } else { 'false' }))
            $writer.WriteEndElement()
        }
        $writer.WriteEndElement()
    }
    $writer.WriteEndElement()
}
finally {
    $writer.Dispose()
}

$lineCount = ($files.Values | ForEach-Object { $_.Count } | Measure-Object -Sum).Sum
$coveredCount = ($files.Values | ForEach-Object { @($_.Values | Where-Object { $_ }).Count } | Measure-Object -Sum).Sum
Write-Host "Sonar generic coverage: $($files.Count) file(s), $coveredCount of $lineCount line(s) covered -> $OutputPath"
