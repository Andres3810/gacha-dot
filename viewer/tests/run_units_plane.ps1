<#
.SYNOPSIS
Checks the Units scene with a private QA wallet, or captures/benchmarks one locale.
.EXAMPLE
.\viewer\tests\run_units_plane.ps1 -Bundle .\oracle\raw\bundle-all-612a-2x -Mode Capture -Language es
.EXAMPLE
.\viewer\tests\run_units_plane.ps1 -Bundle .\oracle\raw\bundle-all-612a-2x -Mode Bench -Full -Clean
.DESCRIPTION
Each invocation creates its own marked directory. -Clean removes only that directory,
also after failure; otherwise its path, log and any captures are retained for inspection.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Bundle,
    [ValidateSet('Headless','Check','Capture','Bench','Fallback','Parse')][string]$Mode = 'Headless',
    [ValidateSet('en','es')][string]$Language = 'en',
    [ValidatePattern('^[1-9]\d{1,3}x[1-9]\d{1,3}$')][string]$Resolution = '1280x720',
    [switch]$Full, [switch]$Clean,
    [string]$Godot = (Join-Path $HOME 'Downloads\godot\Godot_v4.7.2-stable_win64_console.exe')
)
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$bundlePath = (Resolve-Path -LiteralPath $Bundle).Path
if ($bundlePath -match '(?i)(^|[\\/])(?:[^\\/]*perfil-|profile-)[^\\/]*([\\/]|$)|(^|[\\/])(?:perfil|profile)([\\/]|$)' -or -not (Test-Path -LiteralPath (Join-Path $bundlePath 'bundle.json') -PathType Leaf)) { throw 'Select a QA bundle, not a game profile.' }
$repo = Split-Path -Parent $project
$id = [guid]::NewGuid().ToString('N'); $run = (New-Item -ItemType Directory -Path (Join-Path $repo ('.q612-' + $id.Substring(0,8)))).FullName
$keys = 'APPDATA','LOCALAPPDATA','TEMP','TMP','UNITS_QA_ROOT'; $previous = @{}
foreach ($key in $keys) { $previous[$key] = [Environment]::GetEnvironmentVariable($key,'Process') }
$marker = Join-Path $run '.units-qa'; $log = Join-Path $run 'run.log'; $lock = $null; $owns = $false
try {
    foreach ($key in $keys) { [Environment]::SetEnvironmentVariable($key,$run,'Process') }
    [IO.File]::WriteAllText($marker,$id)
    $cli = @('--path',$project,'--audio-driver','Dummy','--resolution',$Resolution)
    if ($Mode -in 'Headless','Parse','Fallback') { $cli += '--headless' } else {
        $lock = New-Object Threading.Mutex($false,'Local\GodotUnitsPlaneQA'); $owns = $lock.WaitOne(0)
        if (-not $owns) { throw 'Another Units graphical run is active.' }
        $cli += '--rendering-method','gl_compatibility','--rendering-driver','opengl3_angle'
    }
    if ($Full) { $cli += '--fullscreen' }
    if ($Mode -eq 'Parse') { $cli += '--check-only' }
    $cli += '--script','res://tests/units_plane_gdext.gd','--','--external-bundle',$bundlePath,'--language',$Language
    if ($Mode -eq 'Fallback') { $cli += '--fallback' }
    if ($Mode -eq 'Capture') { $cli += '--captures' }
    if ($Mode -eq 'Bench') { $cli += '--bench' }
    Write-Output "UNITS_QA_RUN=$run"
    $ErrorActionPreference = 'Continue'
    & $Godot @cli 2>&1 | ForEach-Object { $_.ToString() } | Tee-Object -FilePath $log
    $code = $LASTEXITCODE; $ErrorActionPreference = 'Stop'
    if ($code -ne 0 -or (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|^ERROR:|panicked|ObjectDB instances leaked|RID.*leak') -or
        ($Mode -ne 'Parse' -and -not (Select-String -LiteralPath $log -Pattern '^UNITS_PLANE failures=0 .*orphans=0->0$'))) { throw "Units QA failed (exit $code): $log" }
} finally {
    foreach ($key in $keys) { [Environment]::SetEnvironmentVariable($key,$previous[$key],'Process') }
    if ($owns) { $lock.ReleaseMutex() }; if ($null -ne $lock) { $lock.Dispose() }
    if ($Clean) {
        @'
import os, pathlib, shutil, sys
repo, path, nonce = sys.argv[1:]
p = pathlib.Path(path)
if p.resolve() != pathlib.Path(repo).resolve() / ('.q612-' + nonce[:8]) or p.is_symlink() or (p / '.units-qa').read_text() != nonce:
    raise SystemExit('Refusing to remove an unmarked QA directory')
shutil.rmtree('\\\\?\\' + str(p.resolve()) if os.name == 'nt' else p)
'@ | python - $repo $run $id
        if ($LASTEXITCODE -ne 0 -or (Test-Path -LiteralPath $run)) { throw "Could not clean $run" }
    }
}
