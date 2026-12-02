#Requires -Version 7.4

# Tests for VersionDiscovery.ps1: how Download-And-Package-Software.ps1 resolves an app's latest
# version, URL and filename. Network calls (Invoke-WebRequest, Invoke-RestMethod, the winget
# lookup) are mocked. The scraped apps use their real AppConfig.ps1 entries, so a page-format
# change that breaks a regex (LibreOffice's 2026 redesign) is pinned here with fixture HTML.

BeforeAll {
    . (Join-Path $PSScriptRoot 'TestSandbox.ps1')
    . (Join-Path $repoRoot 'SharedFunctions.ps1')
    . (Join-Path $repoRoot 'VersionDiscovery.ps1')
    Assert-TestSandbox

    # LibreOffice's download page as of 2026-12: direct MSI links for the "fresh" and "still"
    # lines, each listed several times (main button, torrent, other-versions table)
    function New-LibreOfficePage {
        param([string[]]$Versions)
        $links = foreach ($version in $Versions) {
            foreach ($suffix in '', '.torrent', '.mirrorlist') {
                "<a href=`"https://download.documentfoundation.org/libreoffice/stable/$version/win/x86_64/LibreOffice_${version}_Win_x86-64.msi$suffix`">x</a>"
            }
            "<a href=`"https://download.documentfoundation.org/libreoffice/stable/$version/win/aarch64/LibreOffice_${version}_Win_aarch64.msi`">arm</a>"
        }
        "<html><body>$($links -join "`n")</body></html>"
    }

    # A PowerShell 7 HTTP failure: the exception carries the status, while the ErrorRecord's
    # ErrorDetails - what "$_" renders - carries the response body
    function New-HttpErrorRecord {
        $record = [System.Management.Automation.ErrorRecord]::new(
            [System.Exception]::new('Response status code does not indicate success: 404 (Not Found).'),
            'WebCmdletWebResponseException', 'InvalidOperation', $null)
        $record.ErrorDetails = [System.Management.Automation.ErrorDetails]::new("<html>`n`n`n<title>404 Not Found</title>`n`n</html>")
        $record
    }
}

Describe 'Get-LibreOfficeVersionInfo' {
    BeforeAll {
        $libreOffice = Get-AppConfiguration -AppName 'LibreOffice'
    }

    It 'picks the lower ("still") line and builds URL and filename from the templates' {
        $info = Get-LibreOfficeVersionInfo -AppConfig $libreOffice -PageContent (New-LibreOfficePage '26.8.3', '26.2.7') 6>$null

        $info.Version | Should -Be '26.2.7'
        $info.Url | Should -Be 'https://download.documentfoundation.org/libreoffice/stable/26.2.7/win/x86_64/LibreOffice_26.2.7_Win_x86-64.msi'
        $info.Filename | Should -Be 'LibreOffice_26.2.7_Win_x86-64.msi'
    }

    It 'compares versions numerically, so 26.8 is lower than 26.10' {
        # A string sort puts "26.10.1" first and would ship the fresh line as the enterprise one
        $info = Get-LibreOfficeVersionInfo -AppConfig $libreOffice -PageContent (New-LibreOfficePage '26.10.1', '26.8.3') 6>$null

        $info.Version | Should -Be '26.8.3'
    }

    It 'returns $null when the page lists only one line' {
        Get-LibreOfficeVersionInfo -AppConfig $libreOffice -PageContent (New-LibreOfficePage '26.8.3') 6>$null | Should -BeNullOrEmpty
    }

    It 'returns $null when the page has no matching link (e.g. the old type=win-x86_64 links)' {
        $oldPage = '<a href="https://www.libreoffice.org/donate/dl/win-x86_64/26.8.3/de/LibreOffice_26.8.3_Win_x86-64.msi?type=win-x86_64&version=26.8.3&lang=de">x</a>'
        Get-LibreOfficeVersionInfo -AppConfig $libreOffice -PageContent $oldPage 6>$null | Should -BeNullOrEmpty
    }
}

Describe 'Get-DownloadPageVersionInfo' {
    It 'scrapes LibreOffice from the fetched page' {
        Mock Invoke-WebRequest { [pscustomobject]@{ Content = (New-LibreOfficePage '26.8.3', '26.2.7') } }

        $info = Get-DownloadPageVersionInfo -AppConfig (Get-AppConfiguration -AppName 'LibreOffice') 6>$null

        $info.Version | Should -Be '26.2.7'
        Should -Invoke Invoke-WebRequest -Times 1 -ParameterFilter { $Uri -eq 'https://de.libreoffice.org/download/' }
    }

    It 'builds the GIMP URL from the major.minor folder and the full version' {
        Mock Invoke-WebRequest { [pscustomobject]@{ Content = '<a href="https://download.gimp.org/gimp/v3.2/windows/gimp-3.2.10-setup.exe">Download</a>' } }

        $info = Get-DownloadPageVersionInfo -AppConfig (Get-AppConfiguration -AppName 'GIMP') 6>$null

        $info.Version | Should -Be '3.2.10'
        $info.Url | Should -Be 'https://download.gimp.org/gimp/v3.2/windows/gimp-3.2.10-setup.exe'
        $info.Filename | Should -Be 'gimp-3.2.10-setup.exe'
    }

    It 'reads the Google Earth Pro version from its release notes' {
        Mock Invoke-WebRequest { [pscustomobject]@{ Content = '<h2>Google Earth version 7.3.8</h2>' } }

        $info = Get-DownloadPageVersionInfo -AppConfig (Get-AppConfiguration -AppName 'GoogleEarthPro') 6>$null

        $info.Version | Should -Be '7.3.8'
        $info.Url | Should -Be 'https://dl.google.com/dl/earth/client/advanced/current/googleearthprowin-7.3.8-x64.exe'
    }

    It 'returns $null when the page does not match the regex' {
        Mock Invoke-WebRequest { [pscustomobject]@{ Content = '<html>maintenance</html>' } }

        Get-DownloadPageVersionInfo -AppConfig (Get-AppConfiguration -AppName 'GIMP') 6>$null | Should -BeNullOrEmpty
    }

    It 'returns $null for an app without scraping rules here' {
        Mock Invoke-WebRequest { [pscustomobject]@{ Content = 'version 1.2.3' } }
        $config = @{ Name = 'Other'; DownloadPageUrl = 'https://vendor.example/'; DownloadUrlRegex = 'version (\d+\.\d+\.\d+)' }

        Get-DownloadPageVersionInfo -AppConfig $config 6>$null | Should -BeNullOrEmpty
    }
}

Describe 'Get-LatestVersionInfo' {
    BeforeEach {
        $script:hostLines = [System.Collections.Generic.List[string]]::new()
        Mock Write-Host { $script:hostLines.Add("$Object") }
    }

    Context 'source selection' {
        It 'returns the winget manifest result, SHA-256 included' {
            Mock Get-WingetInstallerInfo { [pscustomobject]@{ Version = '3.0.23'; Url = 'https://download.videolan.org/pub/videolan/vlc/3.0.23/win64/vlc-3.0.23-win64.exe'; Sha256 = ('A' * 64); Filename = 'vlc-3.0.23-win64.exe' } }
            $config = @{ Name = 'VLC'; WingetPackageId = 'VideoLAN.VLC'; WingetInstallerType = 'nullsoft'; AllowedDownloadUrlPrefixes = @('https://download.videolan.org/pub/videolan/vlc/'); VersionApiUrl = 'https://ignored.example/' }

            $info = Get-LatestVersionInfo -AppConfig $config

            $info.Version | Should -Be '3.0.23'
            $info.Sha256 | Should -Be ('A' * 64)
            Should -Invoke Get-WingetInstallerInfo -Times 1 -ParameterFilter { $PackageId -eq 'VideoLAN.VLC' -and $Architecture -eq 'x64' -and $InstallerType -eq 'nullsoft' }
        }

        It 'skips a winget app without a manifest instead of falling back' {
            Mock Get-WingetInstallerInfo { $null }
            $config = @{ Name = 'VLC'; WingetPackageId = 'VideoLAN.VLC'; AllowedDownloadUrlPrefixes = @('https://download.videolan.org/'); FallbackUrl = 'https://unverified.example/vlc.exe' }

            Get-LatestVersionInfo -AppConfig $config | Should -BeNullOrEmpty
        }

        It 'reads the version from the vendor API property' {
            Mock Invoke-RestMethod { [pscustomobject]@{ LATEST_FIREFOX_VERSION = '162.0.1' } }

            $info = Get-LatestVersionInfo -AppConfig (Get-AppConfiguration -AppName 'Firefox')

            $info.Version | Should -Be '162.0.1'
            $info.Filename | Should -Be 'Firefox-Setup-162.0.1-de.exe'
            $info.Url | Should -Be 'https://download.mozilla.org/?product=firefox-latest-ssl&os=win64&lang=de'
        }

        It 'takes the matching GitHub release asset and strips the tag prefix' {
            Mock Invoke-RestMethod {
                [pscustomobject]@{
                    tag_name = 'v8.9.10'
                    assets   = @(
                        [pscustomobject]@{ name = 'npp.8.9.10.portable.x64.zip'; browser_download_url = 'https://github.com/x/npp.8.9.10.portable.x64.zip' },
                        [pscustomobject]@{ name = 'npp.8.9.10.Installer.x64.exe'; browser_download_url = 'https://github.com/x/npp.8.9.10.Installer.x64.exe' }
                    )
                }
            }

            $info = Get-LatestVersionInfo -AppConfig (Get-AppConfiguration -AppName 'NotepadPlusPlus')

            $info.Version | Should -Be '8.9.10'
            $info.Filename | Should -Be 'npp.8.9.10.Installer.x64.exe'
            $info.Url | Should -Be 'https://github.com/x/npp.8.9.10.Installer.x64.exe'
        }

        It 'falls back when the GitHub release has no matching asset' {
            Mock Invoke-RestMethod { [pscustomobject]@{ tag_name = 'v9.0'; assets = @([pscustomobject]@{ name = 'source.zip'; browser_download_url = 'https://github.com/x/source.zip' }) } }
            $config = @{ Name = 'Tool'; GitHubApiUrl = 'https://api.github.com/repos/x/y/releases/latest'; GitHubAssetPattern = 'setup\.exe$'; FallbackUrl = 'https://github.com/x/tool-1.0-setup.exe'; FallbackVersion = '1.0'; FilenameTemplate = 'tool-{0}-setup.exe' }

            $info = Get-LatestVersionInfo -AppConfig $config

            $info.Version | Should -Be '1.0'
            $info.Filename | Should -Be 'tool-1.0-setup.exe'
            $script:hostLines | Should -Contain 'Using fallback URL'
        }

        It 'takes the filename of an AppLocker app from its download URL, version "Latest"' {
            $info = Get-LatestVersionInfo -AppConfig (Get-AppConfiguration -AppName 'Chrome')

            $info.Version | Should -Be 'Latest'
            $info.Filename | Should -Be 'googlechromestandaloneenterprise64.msi'
        }

        It 'prefers the recorded fallback filename over the template' {
            # FilenameTemplate cannot always reproduce the real asset name the fallback URL serves
            $config = @{ Name = 'Tool'; FallbackUrl = 'https://vendor.example/Tool_Setup_Final.exe'; FallbackVersion = '2.0'; FallbackFilename = 'Tool_Setup_Final.exe'; FilenameTemplate = 'tool-{0}.exe' }

            (Get-LatestVersionInfo -AppConfig $config).Filename | Should -Be 'Tool_Setup_Final.exe'
        }
    }

    Context 'lookup failures' {
        It 'logs the error message, not the HTTP response body, and falls back' {
            # LibreOffice's moved download page: "$_" printed a screen of blank 404 HTML
            Mock Invoke-WebRequest { throw (New-HttpErrorRecord) }
            $libreOffice = Get-AppConfiguration -AppName 'LibreOffice'

            $info = Get-LatestVersionInfo -AppConfig $libreOffice

            $errorLine = @($script:hostLines | Where-Object { $_ -like 'Error fetching version info:*' })
            $errorLine | Should -HaveCount 1
            $errorLine[0] | Should -Be 'Error fetching version info: Response status code does not indicate success: 404 (Not Found).'
            $info.Version | Should -Be $libreOffice.FallbackVersion
            $info.Url | Should -Be $libreOffice.FallbackUrl
        }

        It 'never falls back to an unverified URL for a winget-pinned app' {
            Mock Get-WingetInstallerInfo { throw 'API rate limit exceeded' }
            $config = @{ Name = 'VLC'; WingetPackageId = 'VideoLAN.VLC'; AllowedDownloadUrlPrefixes = @('https://download.videolan.org/'); FallbackUrl = 'https://unverified.example/vlc.exe' }

            Get-LatestVersionInfo -AppConfig $config | Should -BeNullOrEmpty
            $script:hostLines | Should -Contain 'No unverified fallback for winget-verified apps - skipping this run'
        }

        It 'returns $null when the lookup fails and there is no fallback URL' {
            Mock Invoke-RestMethod { throw 'connection reset' }
            $config = @{ Name = 'Tool'; VersionApiUrl = 'https://vendor.example/api'; VersionApiProperty = 'latest' }

            Get-LatestVersionInfo -AppConfig $config | Should -BeNullOrEmpty
            $script:hostLines | Should -Contain 'Error fetching version info: connection reset'
        }
    }
}
