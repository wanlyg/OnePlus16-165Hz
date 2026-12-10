# 打包 Magisk/KernelSU 模块 zip
# 用法: pwsh -File tools/build.ps1
# 产物: build/oplus165hz-vX.Y.Z.zip （直接刷入 Magisk / KernelSU）

$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
if (-not $root) { $root = (Get-Location).Path }
$moduleDir = Join-Path $root 'module'
$buildDir = Join-Path $root 'build'

$prop = Get-Content (Join-Path $moduleDir 'module.prop')
$version = ($prop | Where-Object { $_ -match '^version=' }) -split '=', 2 | Select-Object -Last 1
$id = ($prop | Where-Object { $_ -match '^id=' }) -split '=', 2 | Select-Object -Last 1

if (-not (Test-Path $buildDir)) { New-Item -ItemType Directory -Path $buildDir | Out-Null }

# 只允许在 build/ 里产出，且 id/version 必须是安全字符（防止路径穿越）
if ($id -notmatch '^[a-z0-9_]+$') { throw "unsafe module id: '$id'" }
if ($version -notmatch '^[A-Za-z0-9._-]+$') { throw "unsafe version: '$version'" }
$zipPath = Join-Path $buildDir "$id-$version.zip"
$zipFull = [System.IO.Path]::GetFullPath($zipPath)
if (-not $zipFull.StartsWith([System.IO.Path]::GetFullPath($buildDir) + [System.IO.Path]::DirectorySeparatorChar)) {
    throw "refusing to write outside build dir: $zipFull"
}
if (Test-Path $zipPath) { Remove-Item $zipPath -Force }

Add-Type -AssemblyName System.IO.Compression
Add-Type -AssemblyName System.IO.Compression.FileSystem

$zip = [System.IO.Compression.ZipFile]::Open($zipPath, 'Create')
try {
    $files = Get-ChildItem -LiteralPath $moduleDir -Recurse -File | Sort-Object FullName
    foreach ($f in $files) {
        $rel = $f.FullName.Substring($moduleDir.Length + 1).Replace('\', '/')
        [void][System.IO.Compression.ZipFileExtensions]::CreateEntryFromFile(
            $zip, $f.FullName, $rel, [System.IO.Compression.CompressionLevel]::Optimal)
    }
} finally {
    $zip.Dispose()
}

$bytes = (Get-Item $zipPath).Length
Write-Host ("built {0}  ({1:N1} KB, {2} files)" -f $zipPath, ($bytes / 1KB), $files.Count)
