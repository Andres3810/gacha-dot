<#
.SYNOPSIS
Runs one isolated Godot capsule QA case. Run each GPU case sequentially.
.EXAMPLE
.\viewer\tests\run_gacha_plane.ps1 -Bundle '.\oracle\raw\bundle-all-611a-2x' -Mode Headless
.EXAMPLE
.\viewer\tests\run_gacha_plane.ps1 -Bundle '\path\to\bundle' -Mode Capture -Language es -Resolution 1280x720
.EXAMPLE
.\viewer\tests\run_gacha_plane.ps1 -Bundle '\path\to\bundle' -Mode Budget -Full
.DESCRIPTION
Creates a fresh, marked run under ignored oracle\raw. Captures and the metrics log
stay there; no test reads the game's remembered bundle or economic profile.
Budget and Capture are mutually exclusive. -Full uses the desktop resolution.
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Bundle,
    [ValidateSet('Headless','Check','Capture','Budget')][string]$Mode = 'Headless',
    [ValidateSet('en','es')][string]$Language = 'en',
    [ValidatePattern('^[1-9]\d{1,3}x[1-9]\d{1,3}$')][string]$Resolution = '1280x720',
    [switch]$Full,
    [string]$Godot = (Join-Path $HOME 'Downloads\godot\Godot_v4.7.2-stable_win64_console.exe')
)
$ErrorActionPreference = 'Stop'
$project = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$repo = Split-Path -Parent $project
$bundlePath = [IO.Path]::GetFullPath($Bundle)
if ($bundlePath -match '(?i)(^|[\\/])(?:[^\\/]*perfil-|profile-)[^\\/]*([\\/]|$)|(^|[\\/])(?:perfil|profile)([\\/]|$)') { throw 'A QA bundle is required, not a game profile.' }
$bundlePath = (Resolve-Path -LiteralPath $bundlePath).Path
$run = (New-Item -ItemType Directory -Path (Join-Path $repo ('oracle\raw\qa-gacha-' + [guid]::NewGuid().ToString('N')))).FullName
$keys = 'APPDATA','LOCALAPPDATA','TEMP','TMP','GACHA_QA_ROOT'
$previous = @{}
foreach ($key in $keys) { $previous[$key] = [Environment]::GetEnvironmentVariable($key,'Process') }
$log = Join-Path $run 'run.log'; $lock = $null; $owns = $false
try {
    if ($Mode -ne 'Headless') {
        $lock = New-Object Threading.Mutex($false,'Local\GodotGachaPlaneQA')
        $owns = $lock.WaitOne(0)
        if (-not $owns) { throw 'Another capsule graphical run is active.' }
    }
    foreach ($key in $keys) { [Environment]::SetEnvironmentVariable($key,$run,'Process') }
    New-Item -ItemType File -Path (Join-Path $run '.gacha-qa') | Out-Null
    $cli = @('--path',$project,'--audio-driver','Dummy','--resolution',$Resolution)
    if ($Mode -eq 'Headless') { $cli += '--headless' } else { $cli += '--rendering-method','gl_compatibility','--rendering-driver','opengl3_angle' }
    if ($Full) { $cli += '--fullscreen' }
    $cli += '--script','res://tests/gacha_plane_gdext.gd','--','--external-bundle',$bundlePath
    if ($Language -eq 'es') { $cli += '--es' }
    if ($Full) { $cli += '--full' }
    if ($Mode -eq 'Capture') { $dest = (New-Item -ItemType Directory (Join-Path $run 'captures')).FullName; $cli += '--captures',$dest }
    if ($Mode -eq 'Budget') { $cli += '--budget' }
    Write-Output "GACHA_QA_RUN=$run"
    # Windows PowerShell can treat redirected native stderr as an ErrorRecord.
    $ErrorActionPreference = 'Continue'
    & $Godot @cli 2>&1 | ForEach-Object { $_.ToString() } | Tee-Object -FilePath $log
    $code = $LASTEXITCODE
    $ErrorActionPreference = 'Stop'
    if ($code -ne 0 -or (Select-String -LiteralPath $log -Pattern 'SCRIPT ERROR|^ERROR:|panicked|ObjectDB instances leaked|RID.*leak') -or -not (Select-String -LiteralPath $log -Pattern '^GACHA_PLANE failures=0 .*orphans=0->0$')) { throw "Gacha QA failed (exit $code): $log" }
} finally {
    foreach ($key in $keys) { [Environment]::SetEnvironmentVariable($key,$previous[$key],'Process') }
    if ($owns) { $lock.ReleaseMutex() }; if ($null -ne $lock) { $lock.Dispose() }
}
