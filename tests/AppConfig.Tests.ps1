#Requires -Version 7.4

# Golden-config guard: characterizes the exact detection/requirement rule shapes and
# command lines that Get-MsiAppConfig / Get-FileAppConfig / Get-ScriptAppConfig produce
# for one representative app per detection type. These tests pin the contract that the
# #9 native Graph migration must preserve.
#
# Fully offline: rule builders and the package metadata parser are native
# (IntuneInterop.ps1), and a minimal .intunewin fixture zip is built in TestDrive.

BeforeAll {
    # The sandbox keeps the version cache absent (FallbackVersion values stay at their
    # deterministic seeds) and resolves detection scripts in $workDir, where the tests place
    # fixture copies they are free to edit.
    . (Join-Path $PSScriptRoot 'TestSandbox.ps1')
    New-Item -ItemType Directory -Path (Join-Path $workDir 'packages\geogebra') -Force | Out-Null
    Copy-Item (Join-Path $repoRoot 'packages\geogebra\Detect-GeoGebraVersion.ps1') (Join-Path $workDir 'packages\geogebra')
    . (Join-Path $repoRoot 'SharedFunctions.ps1')
    Assert-TestSandbox

    $mockProductCode = '{AAAAAAAA-BBBB-CCCC-DDDD-EEEEFFFF0000}'

    # Build a minimal real .intunewin fixture (a zip carrying only the Detection.xml
    # metadata), so Get-InteropPackageMetadata is exercised for real.
    $stagingRoot = Join-Path $TestDrive 'intunewin-staging'
    $metadataDir = Join-Path $stagingRoot 'IntuneWinPackage\Metadata'
    New-Item -ItemType Directory -Path $metadataDir -Force | Out-Null
    @"
<ApplicationInfo>
  <SetupFile>mock-setup.msi</SetupFile>
  <MsiInfo>
    <MsiProductCode>{AAAAAAAA-BBBB-CCCC-DDDD-EEEEFFFF0000}</MsiProductCode>
    <MsiProductVersion>26.02.00.0</MsiProductVersion>
    <MsiPublisher>Mock Publisher GmbH</MsiPublisher>
  </MsiInfo>
</ApplicationInfo>
"@ | Set-Content -Path (Join-Path $metadataDir 'Detection.xml')
    $dummyIntuneWin = Join-Path $TestDrive 'dummy.intunewin'
    [System.IO.Compression.ZipFile]::CreateFromDirectory($stagingRoot, $dummyIntuneWin)
}

Describe 'App config generation (golden guard for issue #8/#9 refactors)' {
    Context 'Get-MsiAppConfig - SevenZip (pure MSI, ProductCodeOnly detection)' {
        BeforeAll {
            $config = Get-MsiAppConfig -AppName 'SevenZip' -Version '26.02' -SetupFile '7z2602-x64.msi' -IntuneWinPath $dummyIntuneWin
        }

        It 'builds an MSI product-code detection rule' {
            $rule = $config.DetectionRules
            $rule.'@odata.type' | Should -Be '#microsoft.graph.win32LobAppProductCodeDetection'
            $rule.productCode | Should -Be $mockProductCode
            $rule.productVersionOperator | Should -Be 'notConfigured'
        }

        It 'takes version and publisher from the MSI metadata' {
            $config.AppVersion | Should -Be '26.02.00.0'
            $config.Publisher | Should -Be 'Mock Publisher GmbH'
        }

        It 'formats the display name with the major version only' {
            $config.DisplayName | Should -Be '7-Zip 26'
        }

        It 'uses the MSI product code in the uninstall command' {
            $config.UninstallCommandLine | Should -Be "msiexec /x $mockProductCode /qn"
        }
    }

    Context 'Get-MsiAppConfig - Chrome (hybrid MSI with file-based detection)' {
        BeforeAll {
            $config = Get-MsiAppConfig -AppName 'Chrome' -Version '151.0.7922.109' -SetupFile 'GoogleChrome-151.0.7922.109-Enterprise-x64.msi' -IntuneWinPath $dummyIntuneWin
        }

        It 'builds a file-system version detection rule instead of a product-code rule' {
            $rule = $config.DetectionRules
            $rule.'@odata.type' | Should -Be '#microsoft.graph.win32LobAppFileSystemDetection'
            $rule.path | Should -Be 'C:\Program Files\Google\Chrome\Application'
            $rule.fileOrFolderName | Should -Be 'chrome.exe'
            $rule.detectionType | Should -Be 'version'
            $rule.operator | Should -Be 'greaterThanOrEqual'
            $rule.detectionValue | Should -Be '151.0.7922.109'
            $rule.check32BitOn64System | Should -BeFalse
        }

        It 'uses the provided version (not MSI metadata) because auto-update outruns the MSI version' {
            $config.AppVersion | Should -Be '151.0.7922.109'
        }

        It 'formats the display name with the major version only' {
            $config.DisplayName | Should -Be 'Google Chrome 151'
        }

        It 'still uses the MSI product code for uninstall' {
            $config.UninstallCommandLine | Should -Be "msiexec /x $mockProductCode /qn"
        }

        It 'pads a short version in the file rule, like the EXE path does' {
            $short = Get-MsiAppConfig -AppName 'Chrome' -Version '151.0.7922' -SetupFile 'GoogleChrome-151.0.7922-Enterprise-x64.msi' -IntuneWinPath $dummyIntuneWin
            $short.DetectionRules.detectionValue | Should -Be '151.0.7922.0' -Because 'hybrid MSI apps use the same file-version comparison as EXE apps'
            $short.AppVersion | Should -Be '151.0.7922'
        }
    }

    Context 'Get-FileAppConfig - Firefox (EXE with file-based detection)' {
        BeforeAll {
            $config = Get-FileAppConfig -AppName 'Firefox' -Version '143.0.1' -SetupFile 'Firefox-Setup-143.0.1-de.exe'
        }

        It 'builds a file-system version detection rule' {
            $rule = $config.DetectionRules
            $rule.'@odata.type' | Should -Be '#microsoft.graph.win32LobAppFileSystemDetection'
            $rule.path | Should -Be 'C:\Program Files\Mozilla Firefox'
            $rule.fileOrFolderName | Should -Be 'firefox.exe'
            $rule.operator | Should -Be 'greaterThanOrEqual'
            $rule.detectionValue | Should -Be '143.0.1.0' -Because 'the agent compares the four-part numeric file version, so the rule value is padded to four parts'
        }

        It 'formats install and uninstall command lines from the templates' {
            $config.InstallCommandLine | Should -Be '"Firefox-Setup-143.0.1-de.exe" /S'
            $config.UninstallCommandLine | Should -Be '"C:\Program Files\Mozilla Firefox\uninstall\helper.exe" /S'
        }

        It 'keeps the full version as AppVersion but only the major version in the display name' {
            $config.AppVersion | Should -Be '143.0.1'
            $config.DisplayName | Should -Be 'Mozilla Firefox 143 (German)'
        }
    }

    Context 'Get-FileAppConfig - VLC (EXE with "equal" file detection from a file-name version)' {
        # The VLC installer carries no version resource, so the deploy falls back to the
        # three-part version in the file name. Intune compares the installed vlc.exe's numeric
        # 3.0.23.0 as a System.Version, and 3.0.23 is not equal to 3.0.23.0 - the rule must be padded.
        BeforeAll {
            $config = Get-FileAppConfig -AppName 'VLC' -Version '3.0.23' -SetupFile 'vlc-3.0.23-win64.exe'
        }

        It 'pads the detection value to four parts while the app version stays as deployed' {
            $config.DetectionRules.operator | Should -Be 'equal'
            $config.DetectionRules.detectionValue | Should -Be '3.0.23.0'
            $config.DetectionRules.fileOrFolderName | Should -Be 'vlc.exe'
            $config.AppVersion | Should -Be '3.0.23' -Because 'displayVersion drives supersedence and the inventory, not detection'
        }
    }

    Context 'Get-FileAppConfig - GIMP (EXE with "equal" file detection on the series-independent binary)' {
        # GIMP 3.2 ships gimp-3.2.exe and gimp-3.exe but no gimp-3.0.exe, so a rule on the
        # minor-versioned name reported every 3.2 install as failed. The installer's version
        # resource is four-part already ("3.2.6.0"); the file-name fallback would be padded.
        BeforeAll {
            $config = Get-FileAppConfig -AppName 'GIMP' -Version '3.2.6.0' -SetupFile 'gimp-3.2.6-setup.exe'
        }

        It 'detects gimp-3.exe in the GIMP 3 bin folder with an "equal" version rule' {
            $rule = $config.DetectionRules
            $rule.'@odata.type' | Should -Be '#microsoft.graph.win32LobAppFileSystemDetection'
            $rule.path | Should -Be 'C:\Program Files\GIMP 3\bin'
            $rule.fileOrFolderName | Should -Be 'gimp-3.exe' -Because 'gimp-3.0.exe does not exist in GIMP 3.2'
            $rule.operator | Should -Be 'equal'
            $rule.detectionValue | Should -Be '3.2.6.0'
        }

        It 'pads a file-name version to four parts' {
            (Get-FileAppConfig -AppName 'GIMP' -Version '3.2.6' -SetupFile 'gimp-3.2.6-setup.exe').DetectionRules.detectionValue |
                Should -Be '3.2.6.0'
        }
    }

    Context 'Get-FileAppConfig - GPG4Win (installer build number is not in the installed file version)' {
        # The installer's version resource is 5.1.2.29656; the kleopatra.exe it installs is
        # 5.1.2.0. A rule on the full version reported every install as failed (BRGEnns, 2026-12).
        BeforeAll {
            $config = Get-FileAppConfig -AppName 'GPG4Win' -Version '5.1.2.29656' -SetupFile 'gpg4win-5.1.2.29656.exe'
        }

        It 'compares kleopatra.exe against the three-part release, padded to four parts' {
            $rule = $config.DetectionRules
            $rule.'@odata.type' | Should -Be '#microsoft.graph.win32LobAppFileSystemDetection'
            $rule.path | Should -Be 'C:\Program Files\Gpg4win\bin'
            $rule.fileOrFolderName | Should -Be 'kleopatra.exe'
            $rule.operator | Should -Be 'greaterThanOrEqual'
            $rule.detectionValue | Should -Be '5.1.2.0'
        }

        It 'keeps the full installer version as the app version' {
            $config.AppVersion | Should -Be '5.1.2.29656' -Because 'displayVersion drives supersedence and the inventory, not detection'
        }
    }

    Context 'Get-MsiAppConfig - Inkscape (MSI that refuses to install over an existing Inkscape)' {
        # The MSI's launch condition fails with 1603 when C:\Program Files\Inkscape\bin\inkscape.exe
        # exists and its own product code is not installed, so upgrades need the bypass property.
        It 'passes INKSCAPE_BYPASS_MSI_LAUNCH_CONDITION=1 on the install command line' {
            $config = Get-MsiAppConfig -AppName 'Inkscape' -Version '1.4.4' -SetupFile 'inkscape-1.4.4-x64.msi' -IntuneWinPath $dummyIntuneWin
            $config.InstallCommandLine | Should -Be 'msiexec /i "inkscape-1.4.4-x64.msi" /qn ALLUSERS=1 INKSCAPE_BYPASS_MSI_LAUNCH_CONDITION=1'
            $config.DetectionRules.'@odata.type' | Should -Be '#microsoft.graph.win32LobAppProductCodeDetection'
        }
    }

    Context 'Get-FileAppConfig - VCRedist (registry existence detection)' {
        BeforeAll {
            $config = Get-FileAppConfig -AppName 'VCRedist' -Version '14.40.33816' -SetupFile 'vc_redist.x64-14.40.33816.exe'
        }

        It 'builds a registry existence detection rule' {
            $rule = $config.DetectionRules
            $rule.'@odata.type' | Should -Be '#microsoft.graph.win32LobAppRegistryDetection'
            $rule.keyPath | Should -Be 'HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\X64'
            $rule.valueName | Should -Be 'Installed'
            $rule.detectionType | Should -Be 'exists'
            $rule.operator | Should -Be 'notConfigured'
        }
    }

    Context 'Get-ScriptAppConfig - GeoGebra (PowerShell script detection, MSI package)' {
        BeforeAll {
            $config = Get-ScriptAppConfig -AppName 'GeoGebra' -Version '6.0.906.2' -SetupFile 'GeoGebra-Windows-Installer-6-6.0.906.2.msi' -IntuneWinPath $dummyIntuneWin
        }

        It 'builds a PowerShell script detection rule' {
            $rule = $config.DetectionRules
            $rule.'@odata.type' | Should -Be '#microsoft.graph.win32LobAppPowerShellScriptDetection'
            $rule.enforceSignatureCheck | Should -BeFalse
            $rule.runAs32Bit | Should -BeFalse
        }

        It 'injects the required version into the detection script content' {
            $scriptText = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($config.DetectionRules.scriptContent))
            $scriptText | Should -Match ([regex]::Escape("`$RequiredVersion = '6.0.906.2'"))
            $scriptText | Should -Not -Match 'param\(' -Because 'the param block must be replaced by the injected version'
        }

        It 'uses the MSI product code for uninstall (MSI package type)' {
            $config.UninstallCommandLine | Should -Be "msiexec /x $mockProductCode /qn"
        }
    }

    Context 'Get-ScriptAppConfig - version injection safety' {
        # A detection script deployed without the injected version never detects the app (or, with
        # a mandatory parameter, hangs the agent for an hour), so the injection must be verified.
        BeforeAll {
            $driveDir = Join-Path $workDir 'packages\googledrive'
            New-Item -ItemType Directory -Path $driveDir -Force | Out-Null
            $driveScript = Join-Path $driveDir 'Detect-GoogleDriveVersion.ps1'
            $realDriveScript = Join-Path $repoRoot 'packages\googledrive\Detect-GoogleDriveVersion.ps1'
        }

        It 'injects the version into the Google Drive script and removes its param block' {
            Copy-Item $realDriveScript $driveScript -Force
            $config = Get-ScriptAppConfig -AppName 'GoogleDrive' -Version '131.0.2.0' -SetupFile 'GoogleDriveSetup-131.0.2.0.exe' -IntuneWinPath $dummyIntuneWin
            $scriptText = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($config.DetectionRules.scriptContent))
            $scriptText | Should -Match ([regex]::Escape("`$RequiredVersion = '131.0.2.0'"))
            $scriptText | Should -Not -Match 'param\('
        }

        It 'refuses to build a rule from a script without the injectable param block' {
            "Write-Output 'installed'`nexit 0`n" | Set-Content $driveScript
            { Get-ScriptAppConfig -AppName 'GoogleDrive' -Version '131.0.2.0' -SetupFile 'GoogleDriveSetup-131.0.2.0.exe' -IntuneWinPath $dummyIntuneWin } |
                Should -Throw -ExpectedMessage '*no*param*RequiredVersion*'
        }

        AfterAll {
            Remove-Item $driveScript -Force -ErrorAction SilentlyContinue
        }
    }

    Context 'Custom detection scripts (DetectionScriptPath)' {
        # Intune marks a script-detected app as installed only when the script exits 0 AND
        # writes to STDOUT; exit 0 with empty output counts as "not installed". A script that
        # forgets the output makes every install report as failed after succeeding and re-runs
        # the installer on each retry (what broke Google Drive until v3.6.1), so every "exit 0"
        # must be preceded by output in its own block. Only the success stream counts: an
        # explicit Write-Output or a bare expression statement ("text", $version). Write-Host
        # targets the Information stream and is deliberately not accepted.
        BeforeAll {
            $scriptApps = @(Get-AllAppNames | Where-Object { (Get-AppConfiguration -AppName $_).DetectionScriptPath })
            $detectionScripts = @{}
            foreach ($name in $scriptApps) {
                $detectionScripts[$name] = Join-Path $repoRoot (Get-AppConfiguration -AppName $name).DetectionScriptPath
            }
        }

        It 'exists in the repository for every script-detected app' {
            $scriptApps.Count | Should -BeGreaterOrEqual 2 -Because 'GeoGebra and Google Drive use script detection'
            foreach ($name in $scriptApps) {
                $detectionScripts[$name] | Should -Exist -Because "$name declares DetectionScriptPath"
            }
        }

        It 'declares RequiredVersion as an optional parameter and exits early when it is missing' {
            # A script uploaded by hand runs without the injected version. A mandatory parameter
            # makes PowerShell prompt for it, and the agent then waits for its 60-minute timeout
            # (observed with Google Drive 122/123/129 in BRGEnns on 2026-09-24); an optional one
            # with an explicit guard exits within a second.
            foreach ($name in $scriptApps) {
                $tokens = $null
                $errors = $null
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($detectionScripts[$name], [ref]$tokens, [ref]$errors)
                $param = $ast.ParamBlock.Parameters | Where-Object { $_.Name.VariablePath.UserPath -eq 'RequiredVersion' }
                $param | Should -Not -BeNullOrEmpty -Because "$name's script must take RequiredVersion for the deploy-time injection"
                ($param.Attributes | ForEach-Object { $_.Extent.Text }) -join ' ' | Should -Not -Match 'Mandatory' -Because "${name}: a mandatory parameter hangs the agent when the version was not injected"

                $guard = $ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.IfStatementAst] -and $node.Clauses[0].Item1.Extent.Text -match 'RequiredVersion'
                }, $true)
                $guard | Should -Not -BeNullOrEmpty -Because "$name's script must exit early when RequiredVersion is empty"
            }
        }

        It 'writes to STDOUT before every "exit 0", which Intune requires to report "installed"' {
            foreach ($name in $scriptApps) {
                $tokens = $null
                $errors = $null
                $ast = [System.Management.Automation.Language.Parser]::ParseFile($detectionScripts[$name], [ref]$tokens, [ref]$errors)
                $errors | Should -BeNullOrEmpty -Because "$name's detection script must parse"

                $exitZero = @($ast.FindAll({
                    param($node)
                    $node -is [System.Management.Automation.Language.ExitStatementAst] -and "$($node.Pipeline.Extent.Text)" -eq '0'
                }, $true))
                $exitZero.Count | Should -BeGreaterOrEqual 1 -Because "$name's detection script needs a detected path"

                foreach ($exit in $exitZero) {
                    # The enclosing block: a StatementBlockAst (if/else/try body) or the script's NamedBlockAst
                    $block = $exit.Parent
                    while ($block -and -not $block.PSObject.Properties['Statements']) { $block = $block.Parent }
                    $outputBefore = @($block.Statements |
                        Where-Object { $_.Extent.StartOffset -lt $exit.Extent.StartOffset } |
                        ForEach-Object { $_.FindAll({
                            param($node)
                            if ($node -is [System.Management.Automation.Language.CommandAst]) {
                                return $node.GetCommandName() -eq 'Write-Output'
                            }
                            # A bare expression statement emits its value to the success stream
                            # (assignments are AssignmentStatementAst, conditions hang off their
                            # if/while node, so neither is a direct child of a statement block)
                            $node -is [System.Management.Automation.Language.PipelineAst] -and
                                $node.Parent.PSObject.Properties['Statements'] -and
                                $node.PipelineElements.Count -eq 1 -and
                                $node.PipelineElements[0] -is [System.Management.Automation.Language.CommandExpressionAst]
                        }, $true) })
                    $outputBefore.Count | Should -BeGreaterOrEqual 1 -Because "$name line $($exit.Extent.StartLineNumber): 'exit 0' without STDOUT output is 'not installed' for Intune"
                }
            }
        }
    }

    Context 'Download-integrity policy (Get-AppConfigPolicyViolation)' {
        It 'accepts the shipped configuration' {
            # AppConfig.ps1 throws at load time on violations, so reaching this test at all
            # already proves compliance - this re-checks explicitly for a readable failure
            $all = @{}
            foreach ($name in (Get-AllAppNames)) { $all[$name] = Get-AppConfiguration -AppName $name }
            Get-AppConfigPolicyViolation -Configurations $all | Should -BeNullOrEmpty
        }

        It 'flags an unsigned installer without a hash source' {
            $violations = @(Get-AppConfigPolicyViolation -Configurations @{ Bad = @{ AllowUnsignedInstaller = $true } })
            $violations.Count | Should -Be 1
            $violations[0] | Should -Match 'AllowUnsignedInstaller requires'
        }

        It 'flags a winget-pinned app without a URL allowlist' {
            @(Get-AppConfigPolicyViolation -Configurations @{ Bad = @{ WingetPackageId = 'X.Y' } })[0] |
                Should -Match 'AllowedDownloadUrlPrefixes'
        }

        It 'flags blank or non-HTTPS allowlist prefixes' {
            @(Get-AppConfigPolicyViolation -Configurations @{ Bad = @{
                WingetPackageId = 'X.Y'
                AllowedDownloadUrlPrefixes = @('https://vendor.example/', '')
            } })[0] | Should -Match 'non-empty https:// prefix' -Because 'a blank prefix would match every URL'

            @(Get-AppConfigPolicyViolation -Configurations @{ Bad = @{
                WingetPackageId = 'X.Y'
                AllowedDownloadUrlPrefixes = @('http://vendor.example/')
            } })[0] | Should -Match 'non-empty https:// prefix'
        }

        It 'matches the scheme case-insensitively, like the runtime allowlist check' {
            Get-AppConfigPolicyViolation -Configurations @{ Ok = @{
                AllowUnsignedInstaller = $true
                WingetPackageId = 'X.Y'
                AllowedDownloadUrlPrefixes = @('HTTPS://vendor.example/')
            } } | Should -BeNullOrEmpty
        }

        It 'flags a prefix without a trailing slash, which could cross an authority boundary' {
            @(Get-AppConfigPolicyViolation -Configurations @{ Bad = @{
                WingetPackageId = 'X.Y'
                AllowedDownloadUrlPrefixes = @('https://vendor.example')
            } })[0] | Should -Match "ending in '/'" -Because 'https://vendor.example would also match https://vendor.example.evil.com/'
        }

        It 'flags whitespace-padded prefixes, which could never match a canonical URL' {
            @(Get-AppConfigPolicyViolation -Configurations @{ Bad = @{
                WingetPackageId = 'X.Y'
                AllowedDownloadUrlPrefixes = @(' https://vendor.example/')
            } })[0] | Should -Match 'surrounding whitespace'
        }

        It 'accepts an unsigned installer that is winget-pinned with a URL allowlist' {
            Get-AppConfigPolicyViolation -Configurations @{ Ok = @{
                AllowUnsignedInstaller = $true
                WingetPackageId = 'X.Y'
                AllowedDownloadUrlPrefixes = @('https://vendor.example/')
            } } | Should -BeNullOrEmpty
        }

        It 'finds an integrity anchor on every configured app' {
            # Every download must be verifiable: Authenticode publisher pin, explicit
            # SHA-256, or a winget manifest hash. A new app missing all three fails here.
            foreach ($name in (Get-AllAppNames)) {
                $cfg = Get-AppConfiguration -AppName $name
                [bool]($cfg.ExpectedPublisher -or $cfg.ExpectedSha256 -or $cfg.WingetPackageId) |
                    Should -BeTrue -Because "$name must pin a publisher, a hash, or a winget manifest"
            }
        }
    }

    Context 'Common settings applied to every generated config' {
        It 'stamps install experience, restart behavior, and an x64/Win11 requirement rule' {
            foreach ($config in @(
                (Get-MsiAppConfig -AppName 'SevenZip' -Version '26.02' -SetupFile '7z2602-x64.msi' -IntuneWinPath $dummyIntuneWin),
                (Get-FileAppConfig -AppName 'Firefox' -Version '143.0.1' -SetupFile 'Firefox-Setup-143.0.1-de.exe')
            )) {
                $config.InstallExperience | Should -Be 'system'
                $config.RestartBehavior | Should -Be 'suppress'
                $config.RequirementRule.allowedArchitectures | Should -Be 'x64'
                $config.RequirementRule.minimumSupportedWindowsRelease | Should -Be 'Windows11_21H2'
            }
        }
    }
}
