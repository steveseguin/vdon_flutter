# Build and release VDO.Ninja Webcam for Windows

Run the PowerShell examples from the root of the public [mobile repository](https://github.com/steveseguin/vdon_flutter). The Windows build is independent of Flutter. Each release ships a per-user x64 installer, a ZIP containing that installer and a quick start, two source archives, and SHA-256 checksums.

## Prepare the release

Use the public commit that contains the Windows changes you intend to ship. Set `AppVersion` in [setup.iss](setup.iss) for a version change. Keep the existing `AppId` so Windows recognizes upgrades. Give each beta its own tag, such as `usb-webcam-v0.1.0-beta.5`. Update the tagged download links in the [setup guide](README.md) for that release. The phone and mobile help pages use the stable setup-guide URL.

Install Visual Studio 2022 C++ Build Tools with the Windows SDK, CMake 3.28 or newer, 64-bit Python 3.13 with Tcl/Tk 8.6, PyInstaller 6.16, Inno Setup 6, Git and the GitHub CLI. The following example keeps build products outside Git. Adjust the input paths to your installation.

```powershell
$repo = 'steveseguin/vdon_flutter'
$version = Read-Host 'Release version, for example 0.1.0-beta.5'
$tag = "usb-webcam-v$version"
$work = Join-Path $env:LOCALAPPDATA "vdon-webcam-build\$tag"
$build = Join-Path $work 'build'
$dist = Join-Path $work 'downloads'
$obs = 'C:\src\obs-studio'
$decoder = 'C:\src\webcam-ffmpeg'
$ffmpegSource = 'C:\src\FFmpeg-9d4ca21220-source.tar.gz'
$platformTools = Join-Path $env:LOCALAPPDATA 'Android\Sdk\platform-tools'
$iscc = Join-Path $env:LOCALAPPDATA 'Programs\Inno Setup 6\ISCC.exe'
$signer = 'C:\signing\sign-one.ps1'

py -3.13 -m venv "$work\venv"
$python = Join-Path $work 'venv\Scripts\python.exe'
& $python -m pip install 'PyInstaller==6.16.0'
```

| Input | What the build consumes |
| --- | --- |
| OBS | Use a Git checkout of the [OBS fork at df43ae2](https://github.com/steveseguin/obs-studio/tree/df43ae24daf2a301335f2570bddab202b6b8db0c), or the revision validated for your release. Run `git -C $obs submodule update --init --recursive -- deps/libdshowcapture/src`. The source packager reads Git's file lists for OBS, libdshowcapture and its capture-device-support submodule. |
| Android Platform Tools | The Windows package supplies ADB, its DLLs and `NOTICE.txt`. Beta 2 used 36.0.2. |
| FFmpeg | Supply `ffmpeg.exe`, `LICENSE.txt` and `BUILDINFO.txt` in `$decoder`. Keep the matching source archive at `$ffmpegSource`. Beta 5 uses revision `9d4ca21220bfd3f06fc8bfc90ddf0f6d0a484611`. To rebuild it, extract the [release source archive](https://github.com/steveseguin/vdon_flutter/releases/tag/usb-webcam-v0.1.0-beta.5), then run `sh /path/to/usb_webcam/windows/build-ffmpeg.sh /path/to/obs` **from the extracted FFmpeg tree** on Linux with a MinGW-w64 cross compiler, NASM and make on PATH. The build adds the VDO.Ninja camera output using the matching OBS shared-memory queue. Copy the resulting EXE and the project GPLv3 license (as `LICENSE.txt`) to `$decoder`. Record both source revisions, the toolchain and license in `BUILDINFO.txt`. Check `ffmpeg -hide_banner -muxers` lists `vdon_camera`. |

When rebuilding from the Windows source ZIP, its `obs` folder can be passed to the installer builder. Use the matching Git checkout with initialized submodules when producing a new source ZIP.

## Build and sign

Pass a private PowerShell signing script as `$signer`. It receives one path, signs the file **in place** with SHA-256 and an RFC 3161 timestamp, and exits nonzero on failure. Accept paths containing spaces and Inno's temporary uninstaller filenames. The release signer and its private key stay outside the source and download folders.

For a certificate available in the current user's Personal store, this is a minimal signing script. Put the Windows SDK's x64 `signtool.exe` on PATH and set `WEBCAM_SIGNER_THUMBPRINT` to the intended certificate before building.

```powershell
param([Parameter(Mandatory, Position=0)][string]$File)
$ErrorActionPreference = 'Stop'
if (!$env:WEBCAM_SIGNER_THUMBPRINT) { throw 'Set the signing certificate thumbprint' }
& signtool.exe sign /sha1 $env:WEBCAM_SIGNER_THUMBPRINT /fd SHA256 /tr http://timestamp.digicert.com /td SHA256 $File
exit $LASTEXITCODE
```

Build from the repository root. Omit the `SigningScript` entry for a local unsigned build.

```powershell
$inputs = @{
    Output = $build
    ObsSource = $obs
    PlatformTools = $platformTools
    FfmpegDirectory = $decoder
    Python = $python
    Inno = $iscc
    SigningScript = $signer
}
& .\usb_webcam\windows\build-installer.ps1 @inputs
$setup = Join-Path $build 'VDO.Ninja Webcam Setup.exe'
```

The build signs the companion, camera DLL and frame writer before calculating the runtime directory name. Inno signs setup and uninstall during compilation. Beta 5 uses Steve Seguin's self-signed Social Stream Ninja certificate. Windows can show **Unknown publisher** even when the digest and timestamp verify. [Public certificate](https://github.com/steveseguin/ssn_app/blob/main/code-signing-cert.pem)

## Package and verify

```powershell
& $python .\usb_webcam\windows\package-release.py --installer $setup --obs $obs --ffmpeg-source $ffmpegSource --output $dist
if ($LASTEXITCODE) { throw 'Packaging failed' }
$exe = 'VDO.Ninja-Webcam-Windows-x64-Setup.exe'
$zip = 'VDO.Ninja-Webcam-Windows-x64.zip'
$assets = @($exe, $zip, 'VDO.Ninja-Webcam-Windows-source.zip',
    (Split-Path $ffmpegSource -Leaf), 'SHA256SUMS.txt') |
    ForEach-Object { (Get-Item -LiteralPath (Join-Path $dist $_) -ErrorAction Stop).FullName }

foreach ($line in Get-Content -LiteralPath "$dist\SHA256SUMS.txt") {
    $digest, $name = $line -split '  ', 2
    if ((Get-FileHash -LiteralPath (Join-Path $dist $name) -Algorithm SHA256).Hash -ne $digest) {
        throw "Checksum mismatch for $name"
    }
}
$unpacked = Join-Path $work 'zip-check'
Expand-Archive -LiteralPath (Join-Path $dist $zip) -DestinationPath $unpacked -Force
if ((Get-FileHash "$unpacked\$exe").Hash -ne (Get-FileHash $setup).Hash) {
    throw 'ZIP contains a different installer'
}
```

1. Install the packaged EXE on a test account. Connect an authorized Android phone, choose a camera and tap **Send camera to PC over USB**. Check moving video in **Preview camera** and in OBS or Chrome at the same time. Minimize the preview and click **Show preview** to restore the same window. Close and reopen it during capture. Exercise an upgrade with the previous version installed.
2. Verify the signature and timestamp on the EXE, the installed uninstaller, and all three project binaries in the active `runtime-*` directory under `%LOCALAPPDATA%\Programs\VDO.Ninja Webcam`. For a publicly trusted signer use `signtool verify /pa /v` and inspect the timestamp. For the project's self-signed certificate, use `osslsigncode verify -CAfile code-signing-cert.pem -TSA-CAfile /etc/ssl/certs/ca-certificates.crt -in "/path/to/file"` on Linux or WSL with the independently obtained project certificate. Check that both signature and timestamp verification succeed. Uninstall on the test account and confirm that the VDO.Ninja camera disappears from a freshly opened camera picker.
3. Check the Windows source ZIP contains the build scripts, camera sources, matching OBS files and both nested dependencies. If the build adds a file, include it in [package-release.py](package-release.py). Try building the camera from the extracted sources when those inputs change.

## Publish on GitHub

Push the intended Windows sources and versioned setup-guide links to the public repository. Run the following from that public checkout. Write the changes, setup link, supported apps and signing information in `$work\release-notes.md`. Use a new tag for revised binaries so earlier downloads retain their checksums.

```powershell
$commit = git rev-parse HEAD
gh release create $tag @assets --repo $repo --target $commit --draft --prerelease --title "VDO.Ninja Webcam for Windows $version" --notes-file "$work\release-notes.md"
```

Check the draft lists all five files with `gh release view $tag --repo $repo --json assets --jq '.assets[].name'`. Publish the beta with `gh release edit $tag --repo $repo --draft=false`. For a stable release, omit `--prerelease` when creating the draft. [GitHub CLI release commands](https://cli.github.com/manual/gh_release_create)

Open the [public setup guide](https://github.com/steveseguin/vdon_flutter/blob/main/usb_webcam/windows/README.md) while signed out. Download the EXE and ZIP, compare their SHA-256 values with the local manifest and verify the downloaded installer's signature. The user-facing links should reach the new assets directly.

**Optional Android packaging.** In the Publisher app checkout, `.\tools\build_android.ps1 -Actions apk -WebcamSetup $setup` embeds the finished installer. Compare the APK's `assets/VDO.Ninja Webcam Setup.exe` with the published EXE by SHA-256. Android APK distribution is a separate release decision.
