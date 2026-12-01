# ============================================================
# COMPILATION INCREMENTALE SCSS -> CSS ET TYPESCRIPT -> JS
# ============================================================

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
$ScssScript = Find-PracticalScriptPath -Name 'scss.ps1' -StartPath $PSScriptRoot
$TypeScriptScript = Find-PracticalScriptPath -Name 'ts.ps1' -StartPath $PSScriptRoot
if (-not $ScssScript -or -not $TypeScriptScript) { throw 'scss.ps1 ou ts.ps1 est introuvable dans le projet.' }

Push-Location $ProjectRoot
try {
    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "       COMPILATION DU PROJET" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan

    $global:ScssCompileFailed = $false
    & $ScssScript
    $ScssHadErrors = $global:ScssCompileFailed

    $global:TypeScriptCompileFailed = $false
    & $TypeScriptScript
    $TypeScriptHadErrors = $global:TypeScriptCompileFailed

    Write-Host ""
    if ($ScssHadErrors -or $TypeScriptHadErrors) {
        Write-Host "La compilation s'est terminee avec des erreurs." -ForegroundColor Red
        throw "Echec de la compilation SCSS ou TypeScript."
    }

    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "       COMPILATION TERMINEE" -ForegroundColor Green
    Write-Host "========================================" -ForegroundColor Cyan
}
finally {
    Pop-Location
}
