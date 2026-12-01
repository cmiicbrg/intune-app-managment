#Requires -Version 7.4

# Tests for tests/tools/ConvertTo-SonarGenericCoverage.ps1, which turns Pester's Cobertura report
# into the generic coverage format SonarQube Cloud imports. A wrong path here does not fail CI -
# Sonar just shows the file as uncovered - so the path mapping is pinned here.

BeforeAll {
    $converter = Join-Path $PSScriptRoot 'tools\ConvertTo-SonarGenericCoverage.ps1'
    $repo = Join-Path $TestDrive 'repo'
    New-Item -ItemType Directory -Path (Join-Path $repo 'packages\tool') -Force | Out-Null
    'x' | Set-Content (Join-Path $repo 'Root.ps1')
    'x' | Set-Content (Join-Path $repo 'packages\tool\Nested.ps1')

    # Converts a Cobertura document and returns the generic report's <file> elements by path
    function Invoke-Converter {
        param([string]$Cobertura)

        $coberturaPath = Join-Path $TestDrive "cobertura-$([guid]::NewGuid().ToString('N')).xml"
        $sonarPath = Join-Path $TestDrive "sonar-$([guid]::NewGuid().ToString('N')).xml"
        $Cobertura | Set-Content -LiteralPath $coberturaPath
        & $converter -CoberturaPath $coberturaPath -OutputPath $sonarPath -RepositoryRoot $repo 6>$null 3>$null
        $report = [xml](Get-Content -LiteralPath $sonarPath -Raw)
        $files = @{}
        foreach ($file in $report.coverage.SelectNodes('file')) { $files[$file.path] = $file }
        return [pscustomobject]@{ Report = $report; Files = $files }
    }
}

Describe 'ConvertTo-SonarGenericCoverage' {
    It 'writes the generic format with covered = hits > 0' {
        $result = Invoke-Converter @"
<coverage><sources><source>$($repo -replace '\\', '/')</source></sources><packages><package name="p"><classes>
  <class name="Root" filename="Root.ps1"><lines><line number="3" hits="0"/><line number="1" hits="2"/></lines></class>
</classes></package></packages></coverage>
"@
        $result.Report.coverage.version | Should -Be '1'
        $lines = @($result.Files['Root.ps1'].lineToCover)
        $lines.lineNumber | Should -Be @('1', '3') -Because 'lines are written in ascending order'
        $lines.covered | Should -Be @('true', 'false')
    }

    It 'makes paths repository-relative with forward slashes when the source root is a subfolder' {
        # Pester's <source> is the common folder of the covered files, not the repository root
        $result = Invoke-Converter @"
<coverage><sources><source>$((Join-Path $repo 'packages') -replace '\\', '/')</source></sources><packages><package name="p"><classes>
  <class name="Nested" filename="tool/Nested.ps1"><lines><line number="5" hits="1"/></lines></class>
</classes></package></packages></coverage>
"@
        $result.Files.Keys | Should -Be @('packages/tool/Nested.ps1')
    }

    It 'resolves each filename against the source root it exists under' {
        $result = Invoke-Converter @"
<coverage><sources><source>$($TestDrive -replace '\\', '/')/elsewhere</source><source>$($repo -replace '\\', '/')</source></sources><packages><package name="p"><classes>
  <class name="Root" filename="Root.ps1"><lines><line number="1" hits="1"/></lines></class>
</classes></package></packages></coverage>
"@
        $result.Files.Keys | Should -Be @('Root.ps1')
    }

    It 'merges repeated entries for one file, covered when any entry was hit' {
        $result = Invoke-Converter @"
<coverage><sources><source>$($repo -replace '\\', '/')</source></sources><packages><package name="p"><classes>
  <class name="A" filename="Root.ps1"><lines><line number="7" hits="1"/><line number="8" hits="0"/></lines></class>
  <class name="B" filename="Root.ps1"><lines><line number="7" hits="0"/><line number="8" hits="0"/></lines></class>
</classes></package></packages></coverage>
"@
        $lines = @($result.Files['Root.ps1'].lineToCover)
        $lines.lineNumber | Should -Be @('7', '8')
        $lines.covered | Should -Be @('true', 'false')
    }

    It 'skips files outside the repository' {
        $result = Invoke-Converter @"
<coverage><sources><source>$($TestDrive -replace '\\', '/')</source></sources><packages><package name="p"><classes>
  <class name="Outside" filename="Outside.ps1"><lines><line number="1" hits="1"/></lines></class>
  <class name="Root" filename="repo/Root.ps1"><lines><line number="1" hits="1"/></lines></class>
</classes></package></packages></coverage>
"@
        $result.Files.Keys | Should -Be @('Root.ps1')
    }

    It 'fails instead of writing an empty report when no file maps into the repository' {
        # What a stale report root produces (Pester's RepoRoot pointing at another checkout):
        # every entry resolves outside -RepositoryRoot
        { Invoke-Converter @"
<coverage><sources><source>$($TestDrive -replace '\\', '/')/other-checkout</source></sources><packages><package name="p"><classes>
  <class name="Root" filename="../../elsewhere/Root.ps1"><lines><line number="1" hits="1"/></lines></class>
</classes></package></packages></coverage>
"@ } | Should -Throw -ExpectedMessage '*No coverage entry*'
    }

    It 'resolves relative arguments against the PowerShell location, not the process directory' {
        # Set-Location does not change the process directory .NET path APIs resolve against
        $location = Join-Path $TestDrive 'relative'
        New-Item -ItemType Directory -Path $location -Force | Out-Null
        @"
<coverage><sources><source>$($repo -replace '\\', '/')</source></sources><packages><package name="p"><classes>
  <class name="Root" filename="Root.ps1"><lines><line number="1" hits="1"/></lines></class>
</classes></package></packages></coverage>
"@ | Set-Content (Join-Path $location 'cobertura.xml')

        Push-Location $location
        try {
            [System.Environment]::CurrentDirectory | Should -Not -Be $location -Because 'the test needs the two directories to differ'
            & $converter -CoberturaPath 'cobertura.xml' -OutputPath 'out/sonar.xml' -RepositoryRoot '../repo' 6>$null
        }
        finally {
            Pop-Location
        }
        Join-Path $location 'out/sonar.xml' | Should -Exist
        ([xml](Get-Content (Join-Path $location 'out/sonar.xml') -Raw)).coverage.file.path | Should -Be 'Root.ps1'
    }
}
