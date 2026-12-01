# Demarre Django depuis la racine du projet detectee par common.ps1.
$CommonScript = Join-Path $PSScriptRoot 'common.ps1'
$SearchDirectory = $PSScriptRoot
while (-not (Test-Path -LiteralPath $CommonScript -PathType Leaf)) {
    $ParentDirectory = Split-Path -Parent $SearchDirectory
    if (-not $ParentDirectory -or $ParentDirectory -eq $SearchDirectory) { throw 'common.ps1 introuvable dans le dossier des scripts ou ses parents.' }
    $SearchDirectory = $ParentDirectory
    $CommonScript = Join-Path $SearchDirectory 'common.ps1'
}
. $CommonScript
$ProjectRoot = Get-PracticalProjectRoot -StartPath $PSScriptRoot
$EnvRoot = Join-Path $ProjectRoot "env\Scripts\Activate.ps1"

if (-not (env)) {
    (Set-ExecutionPolicy -Scope Process -ExecutionPolicy RemoteSigned) ; (& $EnvRoot)
}

