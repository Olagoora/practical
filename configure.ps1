# Modifie les chemins et les compilations d'une zone sans toucher aux sources.

param([switch]$ChangeAll)

$ErrorActionPreference = 'Stop'
$CommonScript = Join-Path $PSScriptRoot 'common.ps1'
$SearchDirectory = $PSScriptRoot
while (-not (Test-Path -LiteralPath $CommonScript -PathType Leaf)) {
    $ParentDirectory = Split-Path -Parent $SearchDirectory
    if (-not $ParentDirectory -or $ParentDirectory -eq $SearchDirectory) { throw 'common.ps1 introuvable dans le dossier des scripts ou ses parents.' }
    $SearchDirectory = $ParentDirectory
    $CommonScript = Join-Path $SearchDirectory 'common.ps1'
}
. $CommonScript
$Config = Get-ProjectConfig

if ($ChangeAll) {
    $UpdatedAreas = [System.Collections.Generic.List[object]]::new()
    foreach ($Area in $Config.Areas) {
        Write-Host "`nConfiguration de la zone '$($Area.Name)'" -ForegroundColor Cyan
        $NewName = Read-Host "Nom de la zone [$($Area.Name)]"
        if (-not [string]::IsNullOrWhiteSpace($NewName)) { $Area.Name = $NewName.Trim() }
        $NewPrefix = Read-Host "Prefixe de chemin utilise par create [$($Area.Prefix)]"
        if (-not [string]::IsNullOrWhiteSpace($NewPrefix)) { $Area.Prefix = $NewPrefix.Trim() }
        foreach ($Extension in @('html', 'scss', 'css', 'ts', 'tsx')) {
            $Area.Files.$Extension = Read-ProjectPath "Dossier source des fichiers .$Extension" ([string]$Area.Files.$Extension)
        }
        $Area.ScssOutput = Read-ProjectPath 'Dossier de sortie CSS compile depuis SCSS' ([string]$Area.ScssOutput)
        $Area.JavaScriptOutput = Read-ProjectPath 'Dossier de sortie JavaScript compile depuis TS/TSX' ([string]$Area.JavaScriptOutput)
        $CurrentOptions = @($Area.TypeScriptOptions) -join ' '
        $Options = Read-Host "Options du compilateur TypeScript (laisser vide pour garder) [$CurrentOptions]"
        if (-not [string]::IsNullOrWhiteSpace($Options)) { $Area.TypeScriptOptions = @($Options -split '\s+') }
        $UpdatedAreas.Add($Area)
    }

    do {
        $AddArea = Read-Host 'Ajouter une autre zone de projet ? (o/N)'
        if ($AddArea -match '^(o|oui|y|yes)$') {
            $NewArea = New-ProjectArea -Index $UpdatedAreas.Count
            if (@($UpdatedAreas | Where-Object { $_.Name -eq $NewArea.Name }).Count -gt 0) { throw "La zone '$($NewArea.Name)' existe deja." }
            $UpdatedAreas.Add($NewArea)
        }
    } while ($AddArea -match '^(o|oui|y|yes)$')

    $Config.Areas = @($UpdatedAreas)
    Save-ProjectConfig -Config $Config
    Write-Host 'Toutes les informations de config.json ont ete mises a jour.' -ForegroundColor Green
    return
}

Write-Host 'Zones configurees :' -ForegroundColor Cyan
foreach ($Area in $Config.Areas) { Write-Host " - $($Area.Prefix)" }
$Choice = Read-Host 'Zone a modifier (ou autre pour en ajouter une)'
$Area = Get-ConfiguredArea -Config $Config -Name ($Choice.Trim())

if (-not $Area -and $Choice.Trim() -match '^(autre|other)$') {
    $Area = New-ProjectArea -Index (@($Config.Areas).Count)
    $Config.Areas = @($Config.Areas) + @($Area)
} elseif (-not $Area) {
    throw "Zone inconnue : $Choice"
} else {
    $Area.Prefix = Read-Host "Prefixe utilise par create.ps1 [$($Area.Prefix)]"
    if ([string]::IsNullOrWhiteSpace($Area.Prefix)) { $Area.Prefix = $Area.Name }
    foreach ($Extension in @('html', 'scss', 'css', 'ts', 'tsx')) {
        $Area.Files.$Extension = Read-ProjectPath "Dossier source des fichiers .$Extension" ([string]$Area.Files.$Extension)
    }
    $Area.ScssOutput = Read-ProjectPath 'Dossier de sortie CSS compile depuis SCSS' ([string]$Area.ScssOutput)
    $Area.JavaScriptOutput = Read-ProjectPath 'Dossier de sortie JavaScript compile depuis TS/TSX' ([string]$Area.JavaScriptOutput)
    $CurrentOptions = @($Area.TypeScriptOptions) -join ' '
    $Options = Read-Host "Options du compilateur TypeScript (laisser vide pour garder) [$CurrentOptions]"
    if (-not [string]::IsNullOrWhiteSpace($Options)) { $Area.TypeScriptOptions = @($Options -split '\s+') }
}

Save-ProjectConfig -Config $Config
Write-Host "Configuration enregistree dans config.json pour '$($Area.Name)'." -ForegroundColor Green
