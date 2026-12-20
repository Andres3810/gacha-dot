param(
    [Parameter(Mandatory)][string]$Godot,
    [string]$IndexPath
)

& (Join-Path $PSScriptRoot 'run_ffi.ps1') -Suite units @PSBoundParameters
