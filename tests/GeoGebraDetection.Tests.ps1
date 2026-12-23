#Requires -Version 7.4

# Tests for packages\geogebra\Detect-GeoGebraVersion.ps1, the Intune detection rule of GeoGebra.
#
# The rule runs on the devices under Windows PowerShell 5.1, while this suite runs in
# PowerShell 7 - so next to the in-process unit tests (which code coverage sees) a few tests
# start the rule in a real powershell.exe, exactly as Deploy-ToIntune.ps1 uploads it. The script
# only reads the registry: nothing here changes the machine running the tests.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSandbox.ps1')

    # Sandbox copy for Get-ScriptAppConfig (it resolves DetectionScriptPath in $workDir)
    New-Item -ItemType Directory -Path (Join-Path $workDir 'packages\geogebra') -Force | Out-Null
    Copy-Item (Join-Path $repoRoot 'packages\geogebra\Detect-GeoGebraVersion.ps1') (Join-Path $workDir 'packages\geogebra')

    # The in-process tests use the repository file, so code coverage sees it. Dot-sourcing
    # defines its functions and runs nothing.
    $detectScript = Join-Path $repoRoot 'packages\geogebra\Detect-GeoGebraVersion.ps1'
    . (Join-Path $repoRoot 'SharedFunctions.ps1')
    . $detectScript
    Assert-TestSandbox

    $windowsPowerShell = (Get-Command 'powershell.exe' -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source

    # A minimal .intunewin (a zip carrying only the Detection.xml metadata): Get-ScriptAppConfig
    # reads the MSI product code from it for the uninstall command
    $stagingRoot = Join-Path $TestDrive 'intunewin-staging'
    $metadataDir = Join-Path $stagingRoot 'IntuneWinPackage\Metadata'
    New-Item -ItemType Directory -Path $metadataDir -Force | Out-Null
    @"
<ApplicationInfo>
  <SetupFile>GeoGebra-Windows-Installer-6-6.0.940.0.msi</SetupFile>
  <MsiInfo>
    <MsiProductCode>{4748282E-2448-11E8-81BC-53A8D56EE868}</MsiProductCode>
    <MsiProductVersion>6.0.940.0</MsiProductVersion>
  </MsiInfo>
</ApplicationInfo>
"@ | Set-Content -Path (Join-Path $metadataDir 'Detection.xml')
    $dummyIntuneWin = Join-Path $TestDrive 'geogebra.intunewin'
    [System.IO.Compression.ZipFile]::CreateFromDirectory($stagingRoot, $dummyIntuneWin)

    # The rule text exactly as Intune gets it: the script with the version injected
    function Get-UploadedRuleText {
        param([string]$Version)

        $rule = (Get-ScriptAppConfig -AppName 'GeoGebra' -Version $Version -SetupFile "GeoGebra-Windows-Installer-6-$Version.msi" -IntuneWinPath $dummyIntuneWin).DetectionRules
        return [System.Text.Encoding]::UTF8.GetString([System.Convert]::FromBase64String($rule.scriptContent))
    }

    function New-TestUninstallEntry {
        param([string]$DisplayName, [string]$DisplayVersion)

        return [pscustomobject]@{ DisplayName = $DisplayName; DisplayVersion = $DisplayVersion }
    }
}

Describe 'ConvertTo-GeoGebraVersion' {
    It 'fills missing parts with 0, so three- and four-part versions compare equal' {
        (ConvertTo-GeoGebraVersion '6.0.940') | Should -Be ([version]'6.0.940.0')
        (ConvertTo-GeoGebraVersion '6.0.940.0') | Should -Be ([version]'6.0.940.0')
        (ConvertTo-GeoGebraVersion '6.0') | Should -Be ([version]'6.0.0.0')
        (ConvertTo-GeoGebraVersion '6.0.940') -eq (ConvertTo-GeoGebraVersion '6.0.940.0') | Should -BeTrue
        [version]'6.0.940' -eq [version]'6.0.940.0' | Should -BeFalse -Because 'this is what the conversion is for'
    }

    It 'accepts a single number, which System.Version does not' {
        (ConvertTo-GeoGebraVersion '6') | Should -Be ([version]'6.0.0.0')
    }

    It 'returns nothing for text that is not a version' {
        ConvertTo-GeoGebraVersion '' | Should -BeNullOrEmpty
        ConvertTo-GeoGebraVersion 'Latest' | Should -BeNullOrEmpty
        ConvertTo-GeoGebraVersion '6.0.940-beta' | Should -BeNullOrEmpty
        ConvertTo-GeoGebraVersion '1.2.3.4.5' | Should -BeNullOrEmpty
    }
}

Describe 'Get-GeoGebraDetectionResult' {
    It '<Name>: detected = <Detected>' -ForEach @(
        @{ Name = 'exactly the required version'; Required = '6.0.940.0'; Installed = @('6.0.940.0')
            Detected = $true; Message = 'GeoGebra 6.0.940.0 matches required version 6.0.940.0' }
        @{ Name = 'a three-part required version against the four-part registry value'; Required = '6.0.940'; Installed = @('6.0.940.0')
            Detected = $true; Message = 'GeoGebra 6.0.940.0 matches required version 6.0.940' }
        @{ Name = 'a newer version installed (the rule of a superseded app)'; Required = '6.0.938.0'; Installed = @('6.0.940.0')
            Detected = $false; Message = 'GeoGebra 6.0.940.0 is newer than required 6.0.938.0' }
        @{ Name = 'an older version installed'; Required = '6.0.941.0'; Installed = @('6.0.940.0')
            Detected = $false; Message = 'GeoGebra 6.0.940.0 is older than required 6.0.941.0' }
        @{ Name = 'GeoGebra not installed'; Required = '6.0.940.0'; Installed = @()
            Detected = $false; Message = 'GeoGebra not found' }
        @{ Name = 'an entry without a usable version'; Required = '6.0.940.0'; Installed = @('')
            Detected = $false; Message = 'GeoGebra not found' }
        @{ Name = 'entries in both registry views'; Required = '6.0.940.0'; Installed = @('6.0.940.0', '6.0.940.0')
            Detected = $true; Message = 'GeoGebra 6.0.940.0 matches required version 6.0.940.0' }
        @{ Name = 'a required version that is not a version'; Required = 'Latest'; Installed = @('6.0.940.0')
            Detected = $false; Message = "RequiredVersion 'Latest' is not a version number" }
    ) {
        $entries = @(New-TestUninstallEntry -DisplayName '7-Zip 26.06 (x64)' -DisplayVersion '26.06.00.0')
        $entries += @($Installed | ForEach-Object { New-TestUninstallEntry -DisplayName 'GeoGebra Classic' -DisplayVersion $_ })

        $result = Get-GeoGebraDetectionResult -Required $Required -Entries $entries
        $result.Detected | Should -Be $Detected
        $result.Message | Should -Be $Message
    }

    It 'takes the highest version when a GeoGebra Classic 5 is installed next to Classic 6' {
        $entries = @(
            New-TestUninstallEntry -DisplayName 'GeoGebra Classic 5' -DisplayVersion '5.2.890.0'
            New-TestUninstallEntry -DisplayName 'GeoGebra Classic' -DisplayVersion '6.0.940.0'
        )
        (Get-GeoGebraDetectionResult -Required '6.0.940.0' -Entries $entries).Detected | Should -BeTrue
        (Get-GeoGebraDetectionResult -Required '6.0.940.0' -Entries ($entries[1], $entries[0])).Detected | Should -BeTrue -Because 'the order of the entries must not matter'
    }

    It 'ignores other products, including ones that merely mention GeoGebra' {
        $entries = @(
            New-TestUninstallEntry -DisplayName 'GeoGebra Graphing' -DisplayVersion '6.0.940.0'
            New-TestUninstallEntry -DisplayName 'Some GeoGebra Classic add-on' -DisplayVersion '6.0.940.0'
        )
        (Get-GeoGebraDetectionResult -Required '6.0.940.0' -Entries $entries).Message | Should -Be 'GeoGebra not found'
    }

    It 'reports "not found" for a device without any uninstall entry' {
        (Get-GeoGebraDetectionResult -Required '6.0.940.0' -Entries @()).Message | Should -Be 'GeoGebra not found'
        (Get-GeoGebraDetectionResult -Required '6.0.940.0' -Entries $null).Message | Should -Be 'GeoGebra not found'
    }
}

Describe 'Get-GeoGebraUninstallEntry' {
    It 'reads name and version of the machine-wide uninstall entries' {
        $entries = @(Get-GeoGebraUninstallEntry)
        $entries.Count | Should -BeGreaterThan 0 -Because 'every Windows installation has entries under the Uninstall key'
        $entries[0].PSObject.Properties.Name | Should -Be @('DisplayName', 'DisplayVersion')
        @($entries | Where-Object { $_.DisplayName }).Count | Should -BeGreaterThan 0
        $entries | ForEach-Object { $_.DisplayName | Should -BeOfType [string]; $_.DisplayVersion | Should -BeOfType [string] }
    }
}

Describe 'The detection rule, run in-process' {
    # "exit" in a script started with the call operator ends that script only; its code arrives
    # in $LASTEXITCODE. What the registry of this machine holds decides the verdict, so the
    # tests assert that text and exit code agree.
    It 'fails fast without the injected version (a copy uploaded by hand)' {
        $output = & $detectScript
        $LASTEXITCODE | Should -Be 1
        "$output" | Should -Match '^RequiredVersion was not injected'
    }

    It 'answers "not detected" with one line for a version nothing installed can match' {
        $output = & $detectScript -RequiredVersion '0.0.0.1'
        $LASTEXITCODE | Should -Be 1
        @($output).Count | Should -Be 1
        "$output" | Should -Match '^GeoGebra (not found|\S+ is newer than required 0\.0\.0\.1)$'
    }

    It 'answers "not detected" for a required version that is not a version' {
        $output = & $detectScript -RequiredVersion 'Latest'
        $LASTEXITCODE | Should -Be 1
        "$output" | Should -Be "RequiredVersion 'Latest' is not a version number"
    }

    It 'detects the GeoGebra Classic installed on this machine, if there is one' {
        $installed = @(Get-GeoGebraUninstallEntry |
            Where-Object { $_.DisplayName -like 'GeoGebra Classic*' -and (ConvertTo-GeoGebraVersion $_.DisplayVersion) } |
            Sort-Object { ConvertTo-GeoGebraVersion $_.DisplayVersion } -Descending)
        if ($installed.Count -eq 0) {
            Set-ItResult -Skipped -Because 'GeoGebra Classic is not installed on this machine'
            return
        }

        $output = & $detectScript -RequiredVersion $installed[0].DisplayVersion
        $LASTEXITCODE | Should -Be 0
        "$output" | Should -Match '^GeoGebra \S+ matches required version '
    }
}

Describe 'The detection rule on Windows PowerShell 5.1' {
    It 'parses without errors in Windows PowerShell 5.1' -Skip:(-not (Get-Command 'powershell.exe' -ErrorAction SilentlyContinue)) {
        $check = Join-Path $TestDrive 'parse-check.ps1'
        @"
`$errors = `$null
[void][System.Management.Automation.Language.Parser]::ParseFile('$detectScript', [ref]`$null, [ref]`$errors)
`$errors | ForEach-Object { Write-Output `$_.Message }
exit @(`$errors).Count
"@ | Set-Content -LiteralPath $check -Encoding ascii
        $output = & $windowsPowerShell -NoProfile -ExecutionPolicy Bypass -File $check 2>&1
        $LASTEXITCODE | Should -Be 0 -Because "$output"
    }

    It 'is pure ASCII (5.1 reads a BOM-less file as ANSI)' {
        [System.IO.File]::ReadAllBytes($detectScript) | Where-Object { $_ -gt 127 } | Should -BeNullOrEmpty
    }

    It 'as uploaded, answers with one line and a matching exit code' -Skip:(-not (Get-Command 'powershell.exe' -ErrorAction SilentlyContinue)) {
        $uploaded = Join-Path $TestDrive 'uploaded-detection.ps1'
        Set-Content -LiteralPath $uploaded -Value (Get-UploadedRuleText -Version '6.0.940.0') -Encoding ascii

        $output = & $windowsPowerShell -NoProfile -ExecutionPolicy Bypass -File $uploaded 2>&1
        $exitCode = $LASTEXITCODE
        # Whatever this machine has installed: text and exit code must be consistent
        if ($exitCode -eq 0) { "$output" | Should -Be 'GeoGebra 6.0.940.0 matches required version 6.0.940.0' }
        else { $exitCode | Should -Be 1; "$output" | Should -Match '^GeoGebra (not found|\S+ is (newer|older) than required 6\.0\.940\.0)$' }
    }

    It 'as uploaded, decides "<Name>" as exit code <ExitCode>' -Skip:(-not (Get-Command 'powershell.exe' -ErrorAction SilentlyContinue)) -ForEach @(
        @{ Name = 'the required version installed (32-bit registry view)'; Entries = '[pscustomobject]@{ DisplayName = "GeoGebra Classic"; DisplayVersion = "6.0.940.0" }'
            ExitCode = 0; ExpectedOutput = '^GeoGebra 6\.0\.940\.0 matches required version 6\.0\.940\.0$' }
        @{ Name = 'the previous version still installed'; Entries = '[pscustomobject]@{ DisplayName = "GeoGebra Classic"; DisplayVersion = "6.0.938.0" }'
            ExitCode = 1; ExpectedOutput = '^GeoGebra 6\.0\.938\.0 is older than required 6\.0\.940\.0$' }
        @{ Name = 'a newer version installed'; Entries = '[pscustomobject]@{ DisplayName = "GeoGebra Classic"; DisplayVersion = "6.0.941.0" }'
            ExitCode = 1; ExpectedOutput = '^GeoGebra 6\.0\.941\.0 is newer than required 6\.0\.940\.0$' }
        @{ Name = 'GeoGebra not installed'; Entries = '[pscustomobject]@{ DisplayName = "7-Zip 26.06 (x64)"; DisplayVersion = "26.06.00.0" }'
            ExitCode = 1; ExpectedOutput = '^GeoGebra not found$' }
        @{ Name = 'an empty Uninstall key'; Entries = ''
            ExitCode = 1; ExpectedOutput = '^GeoGebra not found$' }
        @{ Name = 'a registry that cannot be read'; Entries = 'throw "Requested registry access is not allowed."'
            ExitCode = 1; ExpectedOutput = '^Error detecting GeoGebra: Requested registry access is not allowed\.$' }
    ) {
        # The uploaded rule with its data source replaced right before the verdict, so the
        # verdict itself runs unchanged in the real 5.1 host
        $ruleText = Get-UploadedRuleText -Version '6.0.940.0'
        $verdictLine = '$result = Get-GeoGebraDetectionResult'
        $ruleText | Should -Match ([regex]::Escape($verdictLine))
        $stub = "function Get-GeoGebraUninstallEntry { $Entries }"
        $file = Join-Path $TestDrive "verdict-$([guid]::NewGuid().ToString('N')).ps1"
        Set-Content -LiteralPath $file -Value $ruleText.Replace($verdictLine, "$stub`n    $verdictLine") -Encoding ascii

        # Not "$output": PowerShell variable names are case-insensitive, it would overwrite
        # a test-case value of the same name
        $actual = & $windowsPowerShell -NoProfile -ExecutionPolicy Bypass -File $file 2>&1
        $LASTEXITCODE | Should -Be $ExitCode
        "$actual" | Should -Match $ExpectedOutput
    }

    It 'uploaded by hand (no injected version), fails fast instead of deciding' -Skip:(-not (Get-Command 'powershell.exe' -ErrorAction SilentlyContinue)) {
        $output = & $windowsPowerShell -NoProfile -ExecutionPolicy Bypass -File (Join-Path $workDir 'packages\geogebra\Detect-GeoGebraVersion.ps1') 2>&1
        $LASTEXITCODE | Should -Be 1
        "$output" | Should -Match '^RequiredVersion was not injected'
    }
}
