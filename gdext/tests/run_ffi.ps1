param(
    [Parameter(Mandatory)][string]$Godot,
    [Parameter(Mandatory)][ValidateSet('units','reserves','mods')][string]$Suite,
    [string]$IndexPath
)

$ErrorActionPreference = 'Stop'
$exe = (Resolve-Path -LiteralPath $Godot).Path
if ($IndexPath) {
    if ($Suite -ne 'units') { throw '-IndexPath only applies to units.' }
    $IndexPath = (Resolve-Path -LiteralPath $IndexPath).Path
}
$target = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..\target')).Path
$dll = (Resolve-Path -LiteralPath (Join-Path $target 'debug\chara_gdext.dll')).Path
$qa = Join-Path $target ("$Suite-ffi-" + [guid]::NewGuid().ToString('N'))
$saved = @{}
foreach ($key in 'APPDATA','LOCALAPPDATA','TMP','TEMP') {
    $saved[$key] = [Environment]::GetEnvironmentVariable($key, 'Process')
}
New-Item -ItemType Directory -Path $qa | Out-Null
try {
    foreach ($key in $saved.Keys) {
        $private = New-Item -ItemType Directory -Path (Join-Path $qa $key)
        [Environment]::SetEnvironmentVariable($key, $private.FullName, 'Process')
    }
    $project = (New-Item -ItemType Directory -Path (Join-Path $qa 'project')).FullName
    Copy-Item -LiteralPath $dll -Destination $project
    Copy-Item -LiteralPath (Join-Path $PSScriptRoot "${Suite}_ffi.gd") -Destination $project
    Set-Content -Encoding ASCII -LiteralPath (Join-Path $project 'project.godot') -Value @(
        'config_version=5', '[application]', 'config/name="Native FFI QA"'
    )
    Set-Content -Encoding ASCII -LiteralPath (Join-Path $project "$Suite.gdextension") -Value @(
        '[configuration]', 'entry_symbol="gdext_rust_init"', 'compatibility_minimum="4.7"',
        '[libraries]', 'windows.debug.x86_64="res://chara_gdext.dll"'
    )
    $options = @('--headless', '--log-file', (Join-Path $qa 'engine.log'), '--path', $project, '--script', "res://${Suite}_ffi.gd")
    if ($IndexPath) { $options += @('--', $IndexPath) }
    $log = Join-Path $qa 'godot.log'
    & $exe @options | Tee-Object -FilePath $log
    if ($LASTEXITCODE -ne 0 -or !(Select-String -Quiet -Path $log -Pattern "^${Suite}_FFI checks=[1-9]\d* failures=0$") -or
        (Select-String -Quiet -Path (Join-Path $qa 'engine.log') -Pattern '(?:SCRIPT )?ERROR:')) {
        throw "$Suite FFI failed; see the Godot output above."
    }
} finally {
    foreach ($key in $saved.Keys) { [Environment]::SetEnvironmentVariable($key, $saved[$key], 'Process') }
    Remove-Item -LiteralPath $qa -Recurse -Force
}
