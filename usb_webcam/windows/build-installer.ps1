param(
    [Parameter(Mandatory)] [string]$Output,
    [Parameter(Mandatory)] [string]$ObsSource,
    [Parameter(Mandatory)] [string]$PlatformTools,
    [Parameter(Mandatory)] [string]$FfmpegDirectory,
    [string]$Python = 'python',
    [string]$Inno = 'iscc',
    [string]$SigningScript
)
$ErrorActionPreference = 'Stop'
$Output = [IO.Path]::GetFullPath($Output)
$build = Join-Path $Output 'camera'
$dist = Join-Path $Output 'dist'
$payload = Join-Path $dist 'VDO.Ninja Webcam'
& cmake -S $PSScriptRoot -B $build -A x64 "-DOBS_SOURCE_DIR=$ObsSource"
if ($LASTEXITCODE) { throw 'Camera configuration failed' }
& cmake --build $build --config Release --parallel 2
if ($LASTEXITCODE) { throw 'Camera build failed' }
$ErrorActionPreference = 'Continue' # PyInstaller logs normal progress on stderr.
& $Python -m PyInstaller --noconfirm --onedir --windowed --name 'VDO.Ninja Webcam' --distpath $dist --workpath (Join-Path $Output 'python-build') --specpath $Output (Join-Path $PSScriptRoot 'companion.py')
$ErrorActionPreference = 'Stop'
if ($LASTEXITCODE) { throw 'Companion build failed' }
foreach ($file in @('vdo-ninja-camera.dll', 'vdo-ninja-frames.exe')) {
    Copy-Item -LiteralPath (Join-Path "$build/Release" $file) -Destination $payload
}
foreach ($file in @('adb.exe','AdbWinApi.dll','AdbWinUsbApi.dll','libwinpthread-1.dll')) {
    $source = Join-Path $PlatformTools $file
    if ($file -ne 'libwinpthread-1.dll' -or (Test-Path -LiteralPath $source)) {
        Copy-Item -LiteralPath $source -Destination $payload
    }
}
Copy-Item -LiteralPath (Join-Path $FfmpegDirectory 'ffmpeg.exe') -Destination $payload
$notices = New-Item -ItemType Directory -Force -Path (Join-Path $payload 'licenses')
Copy-Item -LiteralPath (Join-Path $PlatformTools 'NOTICE.txt') -Destination (Join-Path $notices 'platform-tools.txt')
Copy-Item -LiteralPath (Join-Path $FfmpegDirectory 'LICENSE.txt') -Destination (Join-Path $notices 'ffmpeg.txt')
Copy-Item -LiteralPath (Join-Path $FfmpegDirectory 'BUILDINFO.txt') -Destination (Join-Path $notices 'ffmpeg-build.txt')
Copy-Item -LiteralPath (Join-Path $ObsSource 'COPYING') -Destination (Join-Path $notices 'obs.txt')
Copy-Item -LiteralPath (Join-Path $ObsSource 'deps/libdshowcapture/src/COPYING') -Destination (Join-Path $notices 'libdshowcapture.txt')
Copy-Item -LiteralPath (Join-Path $ObsSource 'deps/libdshowcapture/src/external/capture-device-support/LICENSE') -Destination (Join-Path $notices 'capture-device-support.txt')
$pythonHome = & $Python -c 'import sys; print(sys.base_prefix)'
$freezerLicense = & $Python -c "from importlib.metadata import distribution; d=distribution('PyInstaller'); print(next(d.locate_file(f) for f in d.files if f.name == 'COPYING.txt'))"
Copy-Item -LiteralPath (Join-Path $pythonHome 'LICENSE.txt') -Destination (Join-Path $notices 'python.txt')
Copy-Item -LiteralPath (Join-Path $pythonHome 'tcl/tk8.6/license.terms') -Destination (Join-Path $notices 'tk.txt')
Copy-Item -LiteralPath $freezerLicense -Destination (Join-Path $notices 'pyinstaller.txt')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot '../../LICENSE') -Destination (Join-Path $notices 'vdo-ninja.txt')
Copy-Item -LiteralPath (Join-Path $PSScriptRoot 'START-HERE.txt') -Destination $payload
$innoOptions = @()
if ($SigningScript) {
    $signer = (Get-Item -LiteralPath $SigningScript).FullName
    if ([IO.Path]::GetExtension($signer) -ne '.ps1') { throw 'SigningScript must be a PowerShell script.' }
    foreach ($name in @('VDO.Ninja Webcam.exe','vdo-ninja-camera.dll','vdo-ninja-frames.exe')) {
        $path = Join-Path $payload $name
        & powershell.exe -NoProfile -NonInteractive -File $signer $path
        if ($LASTEXITCODE) { throw "Signing failed for $name" }
        $signature = Get-AuthenticodeSignature -LiteralPath $path
        if (-not $signature.SignerCertificate -or -not $signature.TimeStamperCertificate) {
            throw "Missing time-stamped signature on $name"
        }
    }
    # Inno signs the installer and uninstaller with the same external signer.
    $innoOptions = @('/DSignRelease', ('/Swebcam=powershell.exe -NoProfile -NonInteractive -File $q{0}$q $f' -f $signer.Replace('$','$$')))
}
# Camera clients and an existing ADB server can keep DLLs loaded across an
# upgrade. Give each distinct payload its own directory and reuse identical files.
$manifest = foreach ($file in Get-ChildItem -LiteralPath $payload -File -Recurse | Sort-Object FullName) {
    $file.FullName.Substring($payload.Length) + ' ' + (Get-FileHash -LiteralPath $file.FullName).Hash
}
$sha = [Security.Cryptography.SHA256]::Create()
try {
    $digest = $sha.ComputeHash([Text.Encoding]::UTF8.GetBytes(($manifest -join "`n")))
    $payloadId = [BitConverter]::ToString($digest).Replace('-', '').Substring(0, 20)
} finally { $sha.Dispose() }
& $Inno @innoOptions "/DPayload=$payload" "/DPayloadId=$payloadId" "/DOutputPath=$Output" (Join-Path $PSScriptRoot 'setup.iss')
if ($LASTEXITCODE) { throw 'Installer build failed' }
