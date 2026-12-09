param(
    [string]$CameraDll = (Join-Path $PSScriptRoot 'build/Release/vdo-ninja-camera.dll'),
    [switch]$Remove
)
$ErrorActionPreference = 'Stop'
$cameraId = '{79B15037-FBC3-486E-A32C-084310895672}'
$category = '{860BB310-5D01-11D0-BD3B-00A0C911CE86}'
$class = "Software\Classes\CLSID\$cameraId"
$device = "Software\Classes\CLSID\$category\Instance\$cameraId"
$registry = [Microsoft.Win32.RegistryKey]::OpenBaseKey(
    [Microsoft.Win32.RegistryHive]::CurrentUser, [Microsoft.Win32.RegistryView]::Registry64)
try {
    if ($Remove) {
        $registry.DeleteSubKeyTree($device, $false)
        $registry.DeleteSubKeyTree($class, $false)
        return
    }
    $dll = (Resolve-Path -LiteralPath $CameraDll).Path
    $key = $registry.CreateSubKey($class)
    try { $key.SetValue('', 'VDO.Ninja Camera') } finally { $key.Dispose() }
    $key = $registry.CreateSubKey("$class\InprocServer32")
    try {
        $key.SetValue('', $dll)
        $key.SetValue('ThreadingModel', 'Both')
    } finally { $key.Dispose() }
    $key = $registry.CreateSubKey($device)
    try {
        $key.SetValue('CLSID', $cameraId)
        $key.SetValue('FriendlyName', 'VDO.Ninja Camera')
    } finally { $key.Dispose() }
} finally { $registry.Dispose() }
