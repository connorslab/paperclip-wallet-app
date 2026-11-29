; Build against the frozen native app directory produced by build_preview.py.
#ifndef Bundle
#error Supply /DBundle pointing to the complete build output
#endif
#ifndef AppVersion
#error Supply /DAppVersion
#endif
#ifndef Output
#error Supply /DOutput
#endif
#if !FileExists(Bundle + "\PaperclipLauncher\PaperclipJars\PaperclipJars.exe") || !FileExists(Bundle + "\PaperclipLauncher\PaperclipTor\tor\tor.exe")
#error Expected the bundled Jars and Tor executables
#endif

[Setup]
AppId=PaperclipWalletDesktop
AppName=Paperclip Wallet
AppVersion={#AppVersion}
AppPublisher=Paperclip Holdings LLC
DefaultDirName={localappdata}\Programs\Paperclip Wallet
DisableDirPage=yes
DisableProgramGroupPage=yes
PrivilegesRequired=lowest
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
OutputDir={#Output}
OutputBaseFilename=Paperclip-Wallet-{#AppVersion}-windows-x64
Compression=lzma2/fast
UninstallDisplayIcon={app}\PaperclipLauncher.exe
CloseApplications=yes
RestartApplications=no

[Files]
Source: "{#Bundle}\PaperclipLauncher\*"; DestDir: "{app}"; Flags: recursesubdirs createallsubdirs ignoreversion
Source: "{#Bundle}\build-info.json"; DestDir: "{app}"; Flags: ignoreversion

[Icons]
Name: "{userprograms}\Paperclip Wallet"; Filename: "{app}\PaperclipLauncher.exe"
