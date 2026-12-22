# Application Configuration File
# Centralized configuration for all software packages


# Application definitions with all metadata
$script:AppConfigurations = @{
    Firefox = @{
        Name = "Firefox"
        DisplayNameTemplate = "Mozilla Firefox {0} (German)"
        Publisher = "Mozilla"
        Description = "Mozilla Firefox web browser - German version (auto-updates enabled)"
        Folder = "firefox"
        IconFile = "firefox-logo.png"
        IntuneWinPattern = "Firefox-Setup-*-de.intunewin"
        DownloadUrl = "https://download.mozilla.org/?product=firefox-latest-ssl&os=win64&lang=de"
        VersionApiUrl = "https://product-details.mozilla.org/1.0/firefox_versions.json"
        VersionApiProperty = "LATEST_FIREFOX_VERSION"
        FilenameTemplate = "Firefox-Setup-{0}-de.exe"
        PackageType = "EXE"
        InstallCommandTemplate = '"{0}" /S'
        UninstallCommandTemplate = '"C:\Program Files\Mozilla Firefox\uninstall\helper.exe" /S'
        DetectionPath = "C:\Program Files\Mozilla Firefox"
        DetectionFile = "firefox.exe"
        DetectionType = "File"
        DetectionOperator = "greaterThanOrEqual"
        ExpectedPublisher = "Mozilla Corporation"
        AutoUpdate = $true
    }
    
    Chrome = @{
        Name = "Chrome"
        DisplayNameTemplate = "Google Chrome {0}"
        Publisher = "Google LLC"
        Description = "Google Chrome Enterprise web browser (auto-updates enabled)"
        Folder = "chrome"
        IconFile = "chrome-logo.png"
        IntuneWinPattern = "GoogleChrome-*-Enterprise-x64.intunewin"
        DownloadUrl = "https://dl.google.com/chrome/install/googlechromestandaloneenterprise64.msi"
        FilenameTemplate = "GoogleChrome-{0}-Enterprise-x64.msi"
        PackageType = "MSI"
        InstallCommandTemplate = 'msiexec /i "{0}" /qn'
        UninstallCommandTemplate = 'msiexec /x {0} /qn'  # {0} will be MSI product code
        DetectionType = "File"  # Use file detection instead of MSI for auto-update support
        DetectionPath = "C:\Program Files\Google\Chrome\Application"
        DetectionFile = "chrome.exe"
        DetectionOperator = "greaterThanOrEqual"
        VersionExtraction = "AppLocker"  # Extract version after download using Get-AppLockerFileInformation
        ExpectedPublisher = "Google LLC"
        AutoUpdate = $true
    }
    
    SevenZip = @{
        Name = "7-Zip"
        DisplayNameTemplate = "7-Zip {0}"
        Publisher = "Igor Pavlov"
        Description = "7-Zip file archiver"
        Folder = "7zip"
        IconFile = "7zip-logo.png"
        IntuneWinPattern = "7z*-x64.intunewin"
        # The 7-Zip MSI is not Authenticode-signed, so version, URL and SHA-256 come from the
        # winget manifest (independently verified by Microsoft's validation pipeline) and the
        # download is verified against that pinned hash instead of a signature.
        WingetPackageId = "7zip.7zip"
        WingetInstallerType = "wix"  # selects the x64 MSI entry (the EXE entries are "exe")
        # Igor Pavlov publishes releases on both his own site and his GitHub organization, and
        # the winget manifests alternate between them (26.02 -> GitHub, 26.03 -> 7-zip.org)
        AllowedDownloadUrlPrefixes = @(
            "https://www.7-zip.org/a/",
            "https://github.com/ip7z/7zip/releases/download/"
        )
        # No FilenameTemplate: winget-pinned apps store the installer under the manifest
        # URL's real filename, which the version cache records
        PackageType = "MSI"
        InstallCommandTemplate = 'msiexec /i "{0}" /qn'
        UninstallCommandTemplate = 'msiexec /x {0} /qn'  # {0} will be MSI product code
        DetectionType = "MSI"
        DetectionOperator = "ProductCodeOnly"  # Simple product code detection, no version operator needed
        AllowUnsignedInstaller = $true  # signature check replaced by the winget SHA-256 pin above
        AutoUpdate = $true
    }
    
    GIMP = @{
        Name = "GIMP"
        DisplayNameTemplate = "GIMP {0}"
        Publisher = "The GIMP Team"
        Description = "GIMP - GNU Image Manipulation Program"
        Folder = "gimp"
        IconFile = "gimp-logo.png"
        IntuneWinPattern = "gimp-*-setup*.intunewin"
        DownloadPageUrl = "https://www.gimp.org/downloads/"
        DownloadUrlRegex = 'gimp-(\d+\.\d+\.\d+)-setup.*?\.exe'
        DownloadUrlTemplate = "https://download.gimp.org/gimp/v{0}/windows/gimp-{1}-setup.exe"  # {0}=majorMinor, {1}=fullVersion
        FallbackUrl = "https://download.gimp.org/gimp/v3.0/windows/gimp-3.0.6-setup.exe"
        FallbackVersion = "3.0.6"
        FilenameTemplate = "gimp-{0}-setup.exe"
        PackageType = "EXE"
        InstallCommandTemplate = '"{0}" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /ALLUSERS'
        UninstallCommandTemplate = '"C:\Program Files\GIMP 3\uninst\unins000.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART'
        DetectionPath = "C:\Program Files\GIMP 3\bin"
        # GIMP names its binary after the minor series (gimp-3.0.exe, gimp-3.2.exe, ...) and also
        # ships the series-independent gimp-3.exe; detecting the latter survives minor upgrades
        # (a rule on gimp-3.0.exe reported every GIMP 3.2 install as failed)
        DetectionFile = "gimp-3.exe"
        DetectionType = "File"
        DetectionOperator = "equal"
        ExpectedPublisher = "Jernej"
        AutoUpdate = $true
    }
    
    VLC = @{
        Name = "VLC"
        DisplayNameTemplate = "VLC Media Player {0}"
        Publisher = "VideoLAN"
        Description = "VLC media player"
        Folder = "vlc"
        IconFile = "vlc-logo.png"
        IntuneWinPattern = "vlc-*-win64.intunewin"
        # VLC's EXE signature status is unreliable across versions, so version, URL and SHA-256
        # come from the winget manifest and the download is verified against that pinned hash.
        # This also replaces scraping get.videolan.org (a mirror redirector that once served an
        # HTML page as the "installer") with the direct download.videolan.org origin URL.
        WingetPackageId = "VideoLAN.VLC"
        WingetInstallerType = "nullsoft"  # selects the x64 EXE entry (MSI is "wix", portable is "zip")
        AllowedDownloadUrlPrefixes = @("https://download.videolan.org/pub/videolan/vlc/")
        PackageType = "EXE"
        InstallCommandTemplate = '"{0}" /S'
        UninstallCommandTemplate = '"C:\Program Files\VideoLAN\VLC\uninstall.exe" /S'
        DetectionPath = "C:\Program Files\VideoLAN\VLC"
        DetectionFile = "vlc.exe"
        DetectionType = "File"
        DetectionOperator = "equal"
        AllowUnsignedInstaller = $true  # signature check replaced by the winget SHA-256 pin above
        AutoUpdate = $true
    }
    
    NotepadPlusPlus = @{
        Name = "Notepad++"
        DisplayNameTemplate = "Notepad++ {0}"
        Publisher = "Notepad++ Team"
        Description = "Notepad++ text and source code editor"
        Folder = "npp"
        IconFile = "notepadplusplus-logo.png"
        IntuneWinPattern = "npp.*Installer.x64.intunewin"
        GitHubRepo = "notepad-plus-plus/notepad-plus-plus"
        GitHubApiUrl = "https://api.github.com/repos/notepad-plus-plus/notepad-plus-plus/releases/latest"
        GitHubAssetPattern = "Installer\.x64\.exe$"
        FallbackUrl = "https://github.com/notepad-plus-plus/notepad-plus-plus/releases/download/v8.6.9/npp.8.6.9.Installer.x64.exe"
        FallbackVersion = "8.6.9"
        FilenameTemplate = "npp.{0}.Installer.x64.exe"
        PackageType = "EXE"
        InstallCommandTemplate = '"{0}" /S'
        UninstallCommandTemplate = '"C:\Program Files\Notepad++\uninstall.exe" /S'
        DetectionPath = "C:\Program Files\Notepad++"
        DetectionFile = "notepad++.exe"
        DetectionType = "File"
        DetectionOperator = "equal"
        ExpectedPublisher = "NOTEPAD++"
        AutoUpdate = $true
    }
    
    AffinityStudio = @{
        Name = "Affinity Studio"
        DisplayNameTemplate = "Affinity Studio {0}"
        Publisher = "Affinity"
        Description = "Affinity Studio - Creative suite for design, photo editing, and publishing"
        Folder = "affinity"
        IconFile = "affinity-logo.png"
        IntuneWinPattern = "Affinity*.intunewin"
        DownloadUrl = "https://downloads.affinity.studio/Affinity%20x64.exe"
        FilenameTemplate = "Affinity-{0}-x64.exe"
        PackageType = "MSI"  # Note: Downloaded as EXE, must be extracted to MSI manually
        InstallCommandTemplate = 'msiexec /i "{0}" /qn ALLUSERS=1'
        UninstallCommandTemplate = 'msiexec /x {0} /qn'  # {0} will be MSI product code
        DetectionType = "MSI"
        DetectionOperator = "ProductCodeOnly"
        VersionExtraction = "AppLocker"  # Extract version after download using Get-AppLockerFileInformation
        ManualExtraction = $true  # Requires manual extraction: Run downloaded EXE with /extract /defaults
        ExtractionCommand = '"{0}" /extract /defaults'  # Command to extract MSI from EXE
        ExpectedPublisher = "Canva"  # Affinity is now owned by Canva; signature check runs on EXE before extraction
        AutoUpdate = $true
    }
    
    Inkscape = @{
        Name = "Inkscape"
        DisplayNameTemplate = "Inkscape {0}"
        Publisher = "Inkscape Project"
        Description = "Inkscape - Professional vector graphics editor"
        Folder = "inkscape"
        IconFile = "inkscape-logo.png"
        IntuneWinPattern = "inkscape-*.intunewin"
        # The Inkscape MSI has an unreliable signature (self-signed/incomplete cert chain), so
        # version, URL and SHA-256 come from the winget manifest and the download is verified
        # against that pinned hash. Also replaces the two-step release-page/platforms-page scrape.
        WingetPackageId = "Inkscape.Inkscape"
        WingetInstallerType = "wix"  # selects the x64 MSI entry (the EXE entry is "nullsoft")
        AllowedDownloadUrlPrefixes = @("https://media.inkscape.org/dl/resources/file/")
        PackageType = "MSI"
        # The MSI's launch condition aborts the install (exit 1603, "Please uninstall the old
        # Inkscape version first") when C:\Program Files\Inkscape\bin\inkscape.exe exists and
        # this exact product code is not installed - so every upgrade of an existing Inkscape
        # failed (BRGEnns: 1.4.2 and 1.4.4). INKSCAPE_BYPASS_MSI_LAUNCH_CONDITION is the MSI's own
        # switch for that condition; the upgrade table then removes an older MSI install
        # (RemoveExistingProducts right after InstallInitialize) before the new files land.
        InstallCommandTemplate = 'msiexec /i "{0}" /qn ALLUSERS=1 INKSCAPE_BYPASS_MSI_LAUNCH_CONDITION=1'
        UninstallCommandTemplate = 'msiexec /x {0} /qn'  # {0} will be MSI product code
        DetectionType = "MSI"
        DetectionOperator = "ProductCodeOnly"
        AllowUnsignedInstaller = $true  # signature check replaced by the winget SHA-256 pin above
        AutoUpdate = $true
    }
    
    Audacity = @{
        Name = "Audacity"
        DisplayNameTemplate = "Audacity {0}"
        Publisher = "Audacity Team"
        Description = "Audacity - Free, open source, cross-platform audio software"
        Folder = "audacity"
        IconFile = "audacity-logo.png"
        IntuneWinPattern = "audacity-*.intunewin"
        GitHubRepo = "audacity/audacity"
        GitHubApiUrl = "https://api.github.com/repos/audacity/audacity/releases/latest"
        GitHubAssetPattern = "audacity-win-[\d\.]+-64bit\.exe$"
        FallbackUrl = "https://github.com/audacity/audacity/releases/download/Audacity-3.7.5/audacity-win-3.7.5-64bit.exe"
        FallbackVersion = "3.7.5"
        FilenameTemplate = "audacity-win-{0}-64bit.exe"
        PackageType = "EXE"
        InstallCommandTemplate = '"{0}" /VERYSILENT /ALLUSERS /NORESTART'
        UninstallCommandTemplate = '"C:\Program Files\Audacity\unins000.exe" /VERYSILENT'
        DetectionPath = "C:\Program Files\Audacity"
        DetectionFile = "Audacity.exe"
        DetectionType = "File"
        DetectionOperator = "greaterThanOrEqual"
        ExpectedPublisher = "MuseCY"
        AutoUpdate = $true
    }
    
    LibreOffice = @{
        Name = "LibreOffice"
        DisplayNameTemplate = "LibreOffice {0} (German)"
        Publisher = "The Document Foundation"
        Description = "LibreOffice - Free and powerful office suite - German version (Enterprise/Business)"
        Folder = "libreoffice"
        IconFile = "libreoffice-logo.png"
        IntuneWinPattern = "LibreOffice_*.intunewin"
        DownloadPageUrl = "https://de.libreoffice.org/download/"
        DownloadUrlRegex = 'libreoffice/stable/([\d\.]+)/win/x86_64/LibreOffice_[\d\.]+_Win_x86-64\.msi'
        DownloadUrlTemplate = "https://download.documentfoundation.org/libreoffice/stable/{0}/win/x86_64/LibreOffice_{0}_Win_x86-64.msi"  # {0}=version
        # The stable/ tree only keeps the current fresh and still releases - bump this when it 404s
        FallbackUrl = "https://download.documentfoundation.org/libreoffice/stable/26.2.7/win/x86_64/LibreOffice_26.2.7_Win_x86-64.msi"
        FallbackVersion = "26.2.7"
        FilenameTemplate = "LibreOffice_{0}_Win_x86-64.msi"
        PackageType = "MSI"
        InstallCommandTemplate = 'msiexec /i "{0}" /qn ALLUSERS=1'
        UninstallCommandTemplate = 'msiexec /x {0} /qn'  # {0} will be MSI product code
        DetectionType = "MSI"
        DetectionOperator = "ProductCodeOnly"
        ExpectedPublisher = "Document Foundation"
        AutoUpdate = $true
    }
    
    OpenShot = @{
        Name = "OpenShot"
        DisplayNameTemplate = "OpenShot {0}"
        Publisher = "OpenShot Studios, LLC"
        Description = "OpenShot Video Editor - Free, open-source video editor"
        Folder = "openshot"
        IconFile = "openshot-logo.png"
        IntuneWinPattern = "OpenShot-v*-x86_64.intunewin"
        # OpenShot stopped Authenticode-signing with 4.0.0 (3.5.1 was the last release signed by
        # "OpenShot Studios, LLC"), so version, URL and SHA-256 come from the winget manifest and
        # the download is verified against that pinned hash. The manifest still points at the
        # GitHub release asset, whose own SHA-256 digest matches the pin.
        WingetPackageId = "OpenShot.OpenShot"
        WingetInstallerType = "inno"  # one Inno Setup installer per architecture
        AllowedDownloadUrlPrefixes = @("https://github.com/OpenShot/openshot-qt/releases/download/")
        PackageType = "EXE"
        # Inno Setup (registry key {4BB0DCDC-BC24-49EC-8937-72956C33A470}_is1): NSIS-style /S is
        # not an Inno switch, and the uninstaller is unins000.exe
        InstallCommandTemplate = '"{0}" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART /SP- /ALLUSERS'
        UninstallCommandTemplate = '"C:\Program Files\OpenShot Video Editor\unins000.exe" /VERYSILENT /SUPPRESSMSGBOXES /NORESTART'
        DetectionPath = "C:\Program Files\OpenShot Video Editor"
        # The main binary; its file version is the release padded to four parts (4.1.1 -> 4.1.1.0)
        DetectionFile = "openshot-qt.exe"
        DetectionType = "File"
        DetectionOperator = "greaterThanOrEqual"
        AllowUnsignedInstaller = $true  # signature check replaced by the winget SHA-256 pin above
        AutoUpdate = $true
    }
    
    GeoGebra = @{
        Name = "GeoGebra"
        DisplayNameTemplate = "GeoGebra {0}"
        Publisher = "International GeoGebra Institute"
        Description = "GeoGebra - Dynamic mathematics software for all levels of education"
        Folder = "geogebra"
        IconFile = "geogebra-logo.png"
        IntuneWinPattern = "GeoGebra-Windows-Installer-6-*.intunewin"
        DownloadUrl = "https://download.geogebra.org/package/win-msi6"
        FallbackVersion = "6.0.906.2"
        FilenameTemplate = "GeoGebra-Windows-Installer-6-{0}.msi"
        PackageType = "MSI"
        InstallCommandTemplate = 'msiexec /i "{0}" ALLUSERS=2 /qn'
        UninstallCommandTemplate = 'msiexec /x {0} /qn'  # {0} will be MSI product code
        DetectionType = "Script"  # Use PowerShell script detection (MSI Product Code doesn't change between versions)
        DetectionOperator = "ScriptOnly"
        DetectionScriptPath = "packages\geogebra\Detect-GeoGebraVersion.ps1"  # Compares the MSI's DisplayVersion in the uninstall registry key
        VersionExtraction = "AppLocker"  # Extract version after download using Get-AppLockerFileInformation
        SupersedenceType = "Replace"  # Use Replace instead of Update (uninstalls old version)
        ExpectedPublisher = "GeoGebra GmbH"
        AutoUpdate = $true
        # Note: GeoGebra doesn't update MSI Product Code or GeoGebra.exe version between releases.
        # The MSI's ProductVersion does change; the detection script reads it from the registry.
    }
    
    Stellarium = @{
        Name = "Stellarium"
        DisplayNameTemplate = "Stellarium {0}"
        Publisher = "Stellarium team"
        Description = "Stellarium - Free open source planetarium for your computer"
        Folder = "stellarium"
        IconFile = "stellarium-logo.png"
        IntuneWinPattern = "stellarium-*.intunewin"
        GitHubRepo = "Stellarium/stellarium"
        GitHubApiUrl = "https://api.github.com/repos/Stellarium/stellarium/releases/latest"
        GitHubAssetPattern = "stellarium-[\d\.]+-qt6-win64\.exe$"
        FallbackUrl = "https://github.com/Stellarium/stellarium/releases/download/v24.3/stellarium-24.3-qt6-win64.exe"
        FallbackVersion = "24.3"
        FilenameTemplate = "stellarium-{0}-qt6-win64.exe"
        PackageType = "EXE"
        InstallCommandTemplate = '"{0}" /VERYSILENT /NORESTART /ALLUSERS'
        UninstallCommandTemplate = '"C:\Program Files\Stellarium\unins000.exe" /VERYSILENT /NORESTART'
        DetectionPath = "C:\Program Files\Stellarium"
        DetectionFile = "stellarium.exe"
        DetectionType = "File"
        DetectionOperator = "greaterThanOrEqual"
        ExpectedPublisher = "SignPath Foundation"
        AutoUpdate = $true
    }
    
    GoogleDrive = @{
        Name = "GoogleDrive"
        DisplayNameTemplate = "Google Drive {0}"
        Publisher = "Google LLC"
        Description = "Google Drive for Desktop - Access your Google Drive files directly from your computer"
        Folder = "googledrive"
        IconFile = "googledrive-logo.png"
        IntuneWinPattern = "GoogleDriveSetup-*.intunewin"
        DownloadUrl = "https://dl.google.com/drive-file-stream/GoogleDriveSetup.exe"
        FallbackVersion = "Latest"
        FilenameTemplate = "GoogleDriveSetup-{0}.exe"
        PackageType = "EXE"
        InstallCommandTemplate = '"{0}" --silent --desktop_shortcut --skip_launch_new --gsuite_shortcuts=false'
        UninstallCommandTemplate = '"C:\Program Files\Google\Drive File Stream\{0}\GoogleDriveFS.exe" --uninstall --silent'
        DetectionType = "Script"  # Use script detection (version folders: C:\Program Files\Google\Drive File Stream\X.X.X.X\)
        DetectionOperator = "ScriptOnly"
        DetectionScriptPath = "packages\googledrive\Detect-GoogleDriveVersion.ps1"
        VersionExtraction = "AppLocker"
        ExpectedPublisher = "Google LLC"
        AutoUpdate = $true
        # Note: Google Drive installs GoogleDriveFS.exe in versioned subfolders
        # Registry DisplayVersion may not reflect auto-updated version
    }
    
    GoogleEarthPro = @{
        Name = "Google Earth Pro"
        DisplayNameTemplate = "Google Earth Pro {0}"
        Publisher = "Google LLC"
        Description = "Google Earth Pro - 3D globe with GIS data support for education"
        Folder = "googleearthpro"
        IconFile = "googleearthpro-logo.png"
        IntuneWinPattern = "googleearthprowin-*.intunewin"
        DownloadPageUrl = "https://support.google.com/earth/answer/40901?hl=en"
        DownloadUrlRegex = 'Earth version (7\.\d+\.\d+)'
        DownloadUrlTemplate = "https://dl.google.com/dl/earth/client/advanced/current/googleearthprowin-{0}-x64.exe"
        FallbackUrl = "https://dl.google.com/dl/earth/client/advanced/current/googleearthprowin-7.3.7-x64.exe"
        FallbackVersion = "7.3.7"
        FilenameTemplate = "googleearthprowin-{0}-x64.exe"
        PackageType = "EXE"
        InstallCommandTemplate = '"{0}" OMAHA=1'
        UninstallCommandTemplate = '"C:\Program Files\Google\Google Earth Pro\uninstall.exe" /S'
        DetectionType = "File"
        DetectionPath = "C:\Program Files\Google\Google Earth Pro\client"
        DetectionFile = "googleearth.exe"
        DetectionOperator = "greaterThanOrEqual"
        ExpectedPublisher = "Google LLC"
        AutoUpdate = $true
        # Note: OMAHA=1 enables Google's auto-update mechanism
        # Installer has no version metadata; version scraped from release notes page
    }
    
    GPG4Win = @{
        Name = "Gpg4win"
        DisplayNameTemplate = "Gpg4win {0}"
        Publisher = "g10 Code GmbH"
        Description = "Gpg4win - GNU Privacy Guard for Windows with Kleopatra, GpgOL, and GpgEX"
        Folder = "gpg4win"
        IconFile = "gpg4win-logo.png"
        IntuneWinPattern = "gpg4win-*.intunewin"
        DownloadUrl = "https://files.gpg4win.org/gpg4win-latest.exe"
        FallbackVersion = "5.0.2"
        FilenameTemplate = "gpg4win-{0}.exe"
        PackageType = "EXE"
        InstallCommandTemplate = '"{0}" /S'
        UninstallCommandTemplate = '"C:\Program Files\Gpg4win\gpg4win-uninstall.exe" /S'
        DetectionType = "File"
        DetectionPath = "C:\Program Files\Gpg4win\bin"
        DetectionFile = "kleopatra.exe"
        DetectionOperator = "greaterThanOrEqual"
        # The installer's version resource ends in a build number (5.1.2.29656) that the
        # installed kleopatra.exe does not carry (5.1.2.0), so a rule on the full version never
        # matched and every install was reported as failed. Compare the three-part release.
        DetectionVersionParts = 3
        VersionExtraction = "AppLocker"
        ExpectedPublisher = "g10 Code GmbH"
        AutoUpdate = $false
    }
    
    KeePassXC = @{
        Name = "KeePassXC"
        DisplayNameTemplate = "KeePassXC {0}"
        Publisher = "KeePassXC Team"
        Description = "KeePassXC - Cross-platform password manager"
        Folder = "keepassxc"
        IconFile = "keepassxc-logo.png"
        IntuneWinPattern = "KeePassXC-*-Win64.intunewin"
        GitHubRepo = "keepassxreboot/keepassxc"
        GitHubApiUrl = "https://api.github.com/repos/keepassxreboot/keepassxc/releases/latest"
        GitHubAssetPattern = "KeePassXC-[\d\.]+-Win64\.msi$"
        FallbackUrl = "https://github.com/keepassxreboot/keepassxc/releases/download/2.7.12/KeePassXC-2.7.12-Win64.msi"
        FallbackVersion = "2.7.12"
        FilenameTemplate = "KeePassXC-{0}-Win64.msi"
        PackageType = "EXE"
        InstallCommandTemplate = 'powershell.exe -ExecutionPolicy Bypass -File "Install-KeePassXC.ps1"'
        UninstallCommandTemplate = '"C:\Program Files\KeePassXC\Uninstall.exe" /S'
        DetectionType = "File"
        DetectionPath = "C:\Program Files\KeePassXC"
        DetectionFile = "KeePassXC.exe"
        DetectionOperator = "greaterThanOrEqual"
        Dependencies = @("VCRedist")
        ExpectedPublisher = "DroidMonkey Apps"
        AutoUpdate = $true
    }
    
    VCRedist = @{
        Name = "VCRedist"
        DisplayNameTemplate = "Visual C++ Redistributable {0}"
        Publisher = "Microsoft"
        Description = "Microsoft Visual C++ 2015-2022 Redistributable (x64)"
        Folder = "vcredist"
        IconFile = "vcredist-logo.png"
        IntuneWinPattern = "vc_redist*.intunewin"
        DownloadUrl = "https://aka.ms/vs/17/release/vc_redist.x64.exe"
        FallbackVersion = "14.40.33816"
        FilenameTemplate = "vc_redist.x64-{0}.exe"
        PackageType = "EXE"
        InstallCommandTemplate = '"{0}" /install /quiet /norestart'
        UninstallCommandTemplate = '"{0}" /uninstall /quiet /norestart'
        DetectionType = "Registry"
        DetectionPath = "HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\VisualStudio\14.0\VC\Runtimes\X64"
        DetectionValueName = "Installed"
        DetectionOperator = "exists"
        VersionExtraction = "AppLocker"
        ExpectedPublisher = "Microsoft Corporation"
        HideFromPortal = $true
        AutoUpdate = $false
    }
    
    NextExamStudent = @{
        Name = "NextExamStudent"
        DisplayNameTemplate = "Next-Exam Student {0}"
        Publisher = "Bildungsportal"
        Description = "Next-Exam Student - Secure exam environment for student devices (Austrian Ministry of Education)"
        Folder = "nextexam-student"
        IconFile = "nextexam-teacher-logo.png"
        IntuneWinPattern = "Next-Exam-Student_*.intunewin"
        GitHubRepo = "Bildungsportal/next-exam"
        GitHubApiUrl = "https://api.github.com/repos/Bildungsportal/next-exam/releases/latest"
        GitHubAssetPattern = "Next-Exam-Student_[\d\.]+_\d+_x64\.msi$"
        FallbackUrl = "https://github.com/Bildungsportal/next-exam/releases/download/2.1.0.3/Next-Exam-Student_2.1.0.3_20260922_x64.msi"
        FallbackVersion = "2.1.0.3"
        FilenameTemplate = "Next-Exam-Student_{0}_x64.msi"
        PackageType = "MSI"
        InstallCommandTemplate = 'msiexec /i "{0}" /qn ALLUSERS=1'
        UninstallCommandTemplate = 'msiexec /x {0} /qn'  # {0} will be MSI product code
        DetectionType = "MSI"
        DetectionOperator = "ProductCodeOnly"
        # Since 2.1.0.3 the Windows builds are signed via Azure Artifact Signing (see the release
        # notes); the certificate subject names the project's association instead of the
        # maintainer's personal address used up to 1.1.3.1
        ExpectedPublisher = "Open Source Open Schools (OSOS) Austria"
        AutoUpdate = $true
    }
    
    NextExamTeacher = @{
        Name = "NextExamTeacher"
        DisplayNameTemplate = "Next-Exam Teacher {0}"
        Publisher = "Bildungsportal"
        Description = "Next-Exam Teacher - Exam dashboard and control panel for teachers (Austrian Ministry of Education)"
        Folder = "nextexam-teacher"
        IconFile = "nextexam-teacher-logo.png"
        IntuneWinPattern = "Next-Exam-Teacher_*.intunewin"
        GitHubRepo = "Bildungsportal/next-exam"
        GitHubApiUrl = "https://api.github.com/repos/Bildungsportal/next-exam/releases/latest"
        GitHubAssetPattern = "Next-Exam-Teacher_[\d\.]+_\d+_x64\.msi$"
        FallbackUrl = "https://github.com/Bildungsportal/next-exam/releases/download/2.1.0.3/Next-Exam-Teacher_2.1.0.3_20260922_x64.msi"
        FallbackVersion = "2.1.0.3"
        FilenameTemplate = "Next-Exam-Teacher_{0}_x64.msi"
        PackageType = "MSI"
        InstallCommandTemplate = 'msiexec /i "{0}" /qn ALLUSERS=1'
        UninstallCommandTemplate = 'msiexec /x {0} /qn'  # {0} will be MSI product code
        DetectionType = "MSI"
        DetectionOperator = "ProductCodeOnly"
        # Since 2.1.0.3 the Windows builds are signed via Azure Artifact Signing (see the release
        # notes); the certificate subject names the project's association instead of the
        # maintainer's personal address used up to 1.1.3.1
        ExpectedPublisher = "Open Source Open Schools (OSOS) Austria"
        AutoUpdate = $true
    }

    McAfeeRemoval = @{
        Name = "McAfeeRemoval"
        DisplayNameTemplate = "McAfee Removal {0}"
        Publisher = "Intune App Management"
        Description = "Removes the McAfee software preinstalled by the device manufacturer (LiveSafe / Total Protection, the newer McAfee app, WebAdvisor, Safe Connect, Security Scan and the McAfee Store apps), so that Microsoft Defender protects the device. A restart completes the removal."
        Folder = "mcafee-removal"
        IntuneWinPattern = "McAfeeRemoval-*.intunewin"
        # Not a vendor installer that is downloaded and wrapped: New-McAfeeRemovalPackage
        # (McAfeeRemovalPackage.ps1) assembles the package from the two scripts in the package
        # folder and the two pinned McAfee ingredients below. The package version is the one
        # declared in Remove-McAfee.ps1 - raise it there with every change, including a new pin.
        PackageBuilder = "McAfeeRemoval"
        # Ingredient 1: McAfee's Consumer Product Removal tool (MCPR), the official download -
        # the removal recipes for every McAfee consumer product. Pinned to the build this
        # package was put together with: what a new MCPR build deletes on student devices is
        # reviewed before it is rolled out, not picked up silently.
        McprUrl = "https://download.mcafee.com/molbin/iss-loc/SupportTools/MCPR/MCPR.exe"
        McprVersion = "10.5.374.0"
        McprSha256 = "D4D2266A19876BECCC95A97E1E5821EF42D98D503818C1E3F19BE75E9358B100"
        # Ingredient 2: the MCPR engine (mccleanup.exe) of build 10.4.123.0, which replaces the
        # one in MCPR. Engines from 10.5 on validate their parent process and remove nothing
        # unless McAfee's interactive wizard started them; 10.4.123.0 is the last that runs
        # unattended. McAfee no longer offers it, so it comes out of community archives (URLs
        # pinned to a commit) - accepted only as exactly this file with McAfee's signature.
        McprEngineVersion = "10.4.123.0"
        McprEngineSha256 = "74347C1437A0E711AC300CD9A67BE67E92785C15201A9F445D52D55565878461"
        McprEngineArchiveUrls = @(
            "https://raw.githubusercontent.com/kevinmalinoski/Intune-Blog-Resources/e848b562f335bb92fa06904c9749243b745a7617/McAfee%20Removal/MCPR-SOURCE-FILES.zip",
            "https://raw.githubusercontent.com/andrew-s-taylor/public/8051f4b7d05c3c80b64a368701281f27d63c2ffa/De-Bloat/mcafeeclean.zip"
        )
        ExpectedPublisher = "McAfee, LLC"  # both ingredients must carry this signature on top of their pin
        PackageType = "EXE"
        InstallCommandTemplate = 'powershell.exe -NoProfile -ExecutionPolicy Bypass -File "{0}"'
        UninstallCommandTemplate = 'cmd.exe /c exit 0'  # nothing to undo - McAfee is not put back
        # "Installed" means no McAfee product is left. Devices without McAfee are detected right
        # away and never download the package.
        DetectionType = "Script"
        DetectionOperator = "ScriptOnly"
        DetectionScriptPath = "packages\mcafee-removal\Detect-McAfeeRemoval.ps1"
        # The removal needs a restart to finish and says so with exit code 3010: Intune then asks
        # the user to restart (never forces it) instead of ignoring the code like for other apps
        RestartBehavior = "basedOnReturnCode"
        AutoUpdate = $false
    }
}

# A download-URL allowlist entry is only usable when it is a non-empty https:// prefix ending in
# '/' and without surrounding whitespace. A blank prefix would match every URL; whitespace padding
# or a non-HTTPS scheme means the prefix can never match at runtime (mis-pasted allowlist); and
# without a trailing '/' a prefix match could cross an authority boundary ("https://vendor.example"
# would also match "https://vendor.example.evil.com/").
# Case-insensitive like the runtime check in Get-WingetInstallerInfo.
function Test-AppConfigUrlPrefix {
    param($Prefix)

    if ([string]::IsNullOrWhiteSpace($Prefix)) { return $false }
    if ("$Prefix" -ne "$Prefix".Trim()) { return $false }
    if (-not "$Prefix".StartsWith('https://', [System.StringComparison]::OrdinalIgnoreCase)) { return $false }

    return "$Prefix".EndsWith('/')
}

# The policy violations of an assembled package (PackageBuilder): its ingredients are not covered
# by the installer checks, so each one must be pinned by SHA-256, signed by a named publisher and
# fetched over HTTPS.
function Get-AppConfigIngredientViolation {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Name,

        [Parameter(Mandatory=$true)]
        $Configuration
    )

    $violations = @()

    foreach ($pin in 'McprSha256', 'McprEngineSha256') {
        if ("$($Configuration[$pin])" -notmatch '^[0-9A-Fa-f]{64}$') {
            $violations += "${Name}: $pin must be a 64-character SHA-256 - package ingredients must stay verifiable"
        }
    }

    if ([string]::IsNullOrWhiteSpace($Configuration.ExpectedPublisher)) {
        $violations += "${Name}: ExpectedPublisher is required - package ingredients must carry a known signature"
    }

    foreach ($url in @($Configuration.McprUrl) + @($Configuration.McprEngineArchiveUrls)) {
        if (-not "$url".StartsWith('https://', [System.StringComparison]::OrdinalIgnoreCase)) {
            return $violations + "${Name}: every ingredient URL must be an https:// URL (found '$url')"
        }
    }

    return $violations
}

# The policy violations of one app configuration (see Get-AppConfigPolicyViolation).
function Get-AppConfigAppViolation {
    param(
        [Parameter(Mandatory=$true)]
        [string]$Name,

        [Parameter(Mandatory=$true)]
        $Configuration
    )

    $violations = @()

    if ($Configuration.AllowUnsignedInstaller -and -not ($Configuration.WingetPackageId -or $Configuration.ExpectedSha256)) {
        $violations += "${Name}: AllowUnsignedInstaller requires WingetPackageId or ExpectedSha256 - downloads must stay verifiable"
    }

    if ($Configuration.PackageBuilder) {
        $violations += @(Get-AppConfigIngredientViolation -Name $Name -Configuration $Configuration)
    }

    # A typo here would only surface as a rejected upload, after the package has been built
    if ($Configuration.RestartBehavior -and $Configuration.RestartBehavior -notin @('suppress', 'allow', 'basedOnReturnCode', 'force')) {
        $violations += "${Name}: RestartBehavior must be suppress, allow, basedOnReturnCode or force (found '$($Configuration.RestartBehavior)')"
    }

    if (-not $Configuration.WingetPackageId) {
        return $violations
    }

    if (-not $Configuration.AllowedDownloadUrlPrefixes) {
        return $violations + "${Name}: WingetPackageId requires AllowedDownloadUrlPrefixes to pin where installers may be fetched from"
    }

    # One message per app, not per bad entry - the allowlist is fixed as a whole
    foreach ($prefix in $Configuration.AllowedDownloadUrlPrefixes) {
        if (-not (Test-AppConfigUrlPrefix -Prefix $prefix)) {
            return $violations + "${Name}: every AllowedDownloadUrlPrefixes entry must be a non-empty https:// prefix ending in '/' and without surrounding whitespace (found '$prefix')"
        }
    }

    return $violations
}

# Download-integrity policy: every app must anchor the integrity of its downloads somewhere.
# Signed installers are covered by the default Authenticode check (plus ExpectedPublisher);
# an app that opts out of the signature check (AllowUnsignedInstaller) must instead be
# verifiable against a hash - a winget manifest pin or an explicit ExpectedSha256. Returns
# one message per violation; empty means the configuration is compliant.
function Get-AppConfigPolicyViolation {
    param(
        [Parameter(Mandatory=$true)]
        [hashtable]$Configurations
    )

    $violations = @()
    foreach ($name in ($Configurations.Keys | Sort-Object)) {
        $violations += @(Get-AppConfigAppViolation -Name $name -Configuration $Configurations[$name])
    }
    return $violations
}

# Enforced at load time so a config that reopens the unverified-download hole
# (the pre-v3.6 VLC/7-Zip/Inkscape state) cannot even be dot-sourced.
$configPolicyViolations = @(Get-AppConfigPolicyViolation -Configurations $script:AppConfigurations)
if ($configPolicyViolations.Count -gt 0) {
    throw "AppConfig.ps1 download-integrity policy violations:`n - $($configPolicyViolations -join "`n - ")"
}

# Path to the machine-maintained version cache written by Download-And-Package-Software.ps1.
# Also consumed by Save-AppVersionCache in SharedFunctions.ps1. A value set before this file is
# dot-sourced wins: the tests point it into $TestDrive, so neither the overlay below nor a test
# write ever touches the real cache.
if (-not $script:AppVersionCachePath) {
    $script:AppVersionCachePath = Join-Path $PSScriptRoot "AppVersions.json"
}

# The parsed version cache, or $null when there is none or it cannot be read.
function Read-AppVersionCache {
    param([string]$Path)

    if (-not (Test-Path $Path)) {
        return $null
    }

    try {
        return Get-Content -Path $Path -Raw -ErrorAction Stop | ConvertFrom-Json -ErrorAction Stop
    }
    catch {
        Write-Warning "Ignoring unreadable version cache '$Path': $($_.Exception.Message)"
        return $null
    }
}

# $true when the seed in this file is demonstrably newer than the cached version - the only case
# in which the cache does not win. Unparseable on either side means the cache wins.
function Test-AppConfigSeedIsNewer {
    param($SeedVersion, $CachedVersion)

    if (-not $SeedVersion) { return $false }

    $seedParsed = $null
    $cachedParsed = $null
    if (-not [version]::TryParse($SeedVersion, [ref]$seedParsed)) { return $false }
    if (-not [version]::TryParse($CachedVersion, [ref]$cachedParsed)) { return $false }

    return $seedParsed -gt $cachedParsed
}

# Overlays one cache entry onto its (by-reference) app configuration.
function Update-AppConfigFromCache {
    param($AppConfig, $Cached)

    if ([string]::IsNullOrWhiteSpace($Cached.Version)) {
        return
    }
    if (Test-AppConfigSeedIsNewer -SeedVersion $AppConfig.FallbackVersion -CachedVersion $Cached.Version) {
        return
    }

    $AppConfig.FallbackVersion = $Cached.Version
    if ($Cached.Url) { $AppConfig.FallbackUrl = $Cached.Url }
    # Recorded alongside the URL because FilenameTemplate cannot always reproduce the real
    # asset name (7-Zip's 7z2602-x64.msi, Inkscape's dated builds, Next-Exam's build stamps)
    if ($Cached.Filename) { $AppConfig.FallbackFilename = $Cached.Filename }
}

# Overlay the last successfully downloaded version/URL/filename onto the seed fallbacks defined
# above, so FallbackVersion and FallbackUrl stay current without anyone editing this file.
#
# The cache only ever records installers that downloaded *and* passed integrity verification, so
# it is normally ahead of the seeds. Where both sides parse as [version] the higher one wins,
# which means a stale cache can never drag a freshly pulled AppConfig.ps1 backwards - that is what
# makes it safe to auto-resolve AppVersions.json merges in favour of the local copy (.gitattributes).
function Import-AppVersionCache {
    $cache = Read-AppVersionCache -Path $script:AppVersionCachePath
    if (-not $cache -or -not $cache.Apps) {
        return
    }

    foreach ($entry in $cache.Apps.PSObject.Properties) {
        # Silently ignore apps the cache knows about but this config no longer defines
        if ($script:AppConfigurations.ContainsKey($entry.Name)) {
            Update-AppConfigFromCache -AppConfig $script:AppConfigurations[$entry.Name] -Cached $entry.Value
        }
    }
}

Import-AppVersionCache

# Common settings
$script:CommonSettings = @{
    Architecture = "x64"
    MinimumOS = "W11_21H2"
    InstallExperience = "system"
    RestartBehavior = "suppress"
    DetectionOperator = "greaterThanOrEqual"
    Check32BitOn64System = $false
}

# Export function to get app configuration
function Get-AppConfiguration {
    param(
        [Parameter(Mandatory=$true)]
        [string]$AppName
    )
    
    if (-not $script:AppConfigurations.ContainsKey($AppName)) {
        Write-Host "Unknown application: $AppName" -ForegroundColor Red
        Write-Host "Available applications: $($script:AppConfigurations.Keys -join ', ')" -ForegroundColor Yellow
        return $null
    }
    
    return $script:AppConfigurations[$AppName]
}

# Export function to get all app names
function Get-AllAppNames {
    return $script:AppConfigurations.Keys | Sort-Object
}

# Export function to get common settings
function Get-CommonSettings {
    return $script:CommonSettings
}
