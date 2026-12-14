param(
  [string]$DevEcoHome = 'C:\Program Files\Huawei\DevEco Studio'
)

$ErrorActionPreference = 'Stop'
$devEco = (Resolve-Path -LiteralPath $DevEcoHome).Path
$node = Join-Path $devEco 'tools/node/node.exe'
$hvigor = Join-Path $devEco 'tools/hvigor/bin/hvigorw.js'
$env:DEVECO_SDK_HOME = Join-Path $devEco 'sdk'
$env:JAVA_HOME = Join-Path $devEco 'jbr'
$env:Path = (Join-Path $env:JAVA_HOME 'bin') + [System.IO.Path]::PathSeparator + $env:Path

# Hvigor rejects project paths that contain Chinese characters.
$tempRoot = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath()).TrimEnd('\')
$stageName = 'si-' + [Guid]::NewGuid().ToString('N').Substring(0, 8)
$stage = New-Item -ItemType Directory -Path (Join-Path $tempRoot $stageName)
try {
  foreach ($item in @('AppScope', 'hvigor', 'build-profile.json5', 'hvigorfile.ts', 'oh-package.json5')) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot $item) -Destination $stage.FullName -Recurse
  }
  $entry = New-Item -ItemType Directory -Path (Join-Path $stage.FullName 'entry')
  foreach ($item in @('src', 'build-profile.json5', 'hvigorfile.ts', 'oh-package.json5')) {
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot "entry/$item") -Destination $entry.FullName -Recurse
  }

  Push-Location -LiteralPath $stage.FullName
  try {
    & $node $hvigor assembleHap --mode module -p product=default -p module=entry@default -p buildMode=debug --no-daemon
    if ($LASTEXITCODE -ne 0) {
      throw "Hvigor exited with code $LASTEXITCODE."
    }
  } finally {
    Pop-Location
  }

  $output = New-Item -ItemType Directory -Path (Join-Path $PSScriptRoot 'dist') -Force
  $version = (Get-Content -LiteralPath (Join-Path $stage.FullName 'AppScope/app.json5') -Raw -Encoding UTF8 |
    ConvertFrom-Json).app.versionName
  $hap = Join-Path $output.FullName "SoundIsle-$version-unsigned.hap"
  $compiled = Join-Path $entry.FullName 'build/default/outputs/default/entry-default-unsigned.hap'
  Copy-Item -LiteralPath $compiled -Destination $hap -Force
  Write-Output $hap
} finally {
  if ($stage.Parent.FullName.TrimEnd('\') -eq $tempRoot -and $stage.Name -eq $stageName) {
    cmd /c "rd /s /q `"$($stage.FullName)`"" 2>$null
  }
}
