param (
    [Parameter(Mandatory = $true, Position = 0)]
    [string]$Path,
    [switch]$Html
)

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
$NormalizedPath = $Path.Trim().Replace('/', '\')
if ($NormalizedPath -ne '*' -and ([System.IO.Path]::IsPathRooted($NormalizedPath) -or $NormalizedPath -match '(^|\\)\.\.(\\|$)')) {
    throw "Le chemin doit etre relatif au projet et ne peut pas contenir '..' : $Path"
}

$Area = $null
$SubPath = $null
# Syntaxes acceptees : prefixe/chemin, chemin relatif a une racine configuree,
# ou simplement chemin/nom (dans ce cas le script demande la zone).
foreach ($CandidateArea in $Config.Areas) {
    if ($NormalizedPath -match ('^' + [regex]::Escape($CandidateArea.Prefix) + '\\')) {
        $Area = $CandidateArea
        $SubPath = $NormalizedPath.Substring($CandidateArea.Prefix.Length).TrimStart('\')
        break
    }
}

if (-not $Area) {
    $RootMappings = foreach ($CandidateArea in $Config.Areas) {
        foreach ($Extension in @('html', 'scss', 'css', 'ts', 'tsx')) {
            $Root = [string]$CandidateArea.Files.$Extension
            if ($Root) { [pscustomobject]@{ Area = $CandidateArea; Root = $Root.TrimEnd('\'); Extension = $Extension } }
        }
    }
    foreach ($Mapping in ($RootMappings | Sort-Object { $_.Root.Length } -Descending)) {
        $RootPrefix = $Mapping.Root.Replace('/', '\') + '\'
        if ($NormalizedPath.StartsWith($RootPrefix, [System.StringComparison]::OrdinalIgnoreCase)) {
            $Area = $Mapping.Area
            $SubPath = $NormalizedPath.Substring($RootPrefix.Length)
            break
        }
    }
}

if (-not $Area) {
    $AreaNames = @($Config.Areas | ForEach-Object { $_.Prefix }) -join ', '
    $Choice = Read-Host "Dans quelle zone/projet ? ($AreaNames ou autre)"
    if ([string]::IsNullOrWhiteSpace($Choice)) { throw 'Aucune zone choisie.' }
    $Area = Get-ConfiguredArea -Config $Config -Name $Choice.Trim()
    if (-not $Area -and $Choice.Trim() -match '^(autre|other)$') {
        $Area = New-ProjectArea -Index (@($Config.Areas).Count)
        $Config.Areas = @($Config.Areas) + @($Area)
        Save-ProjectConfig -Config $Config
        Write-Host "Zone '$($Area.Name)' ajoutee a config.json." -ForegroundColor Green
    }
    if (-not $Area) { throw "Zone inconnue : $Choice. Choisis une zone configuree ou 'autre'." }
    $SubPath = $NormalizedPath
}

$SubPath = $SubPath.TrimStart('\')
$CreateAll = $SubPath -eq '*'
$Stems = [System.Collections.Generic.List[string]]::new()

if ($CreateAll) {
    # Avec --html, seules les pages HTML servent de sources; sinon toutes les
    # extensions configurees peuvent fournir les noms des fichiers compagnons.
    # Le HashSet evite de traiter plusieurs fois le meme nom present dans plusieurs racines.
    $SeenStems = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $SourceTypes = if ($Html) { @('html') } else { @('html', 'scss', 'css', 'ts', 'tsx') }
    foreach ($Type in $SourceTypes) {
        $ConfiguredRoot = [string]$Area.Files.$Type
        if (-not $ConfiguredRoot) { continue }
        $ResolvedRoot = Resolve-ProjectPath $ConfiguredRoot
        if (-not (Test-Path -LiteralPath $ResolvedRoot -PathType Container)) { continue }
        $RootPrefix = $ResolvedRoot.TrimEnd('\') + '\'
        foreach ($SourceFile in Get-ChildItem -LiteralPath $ResolvedRoot -File -Recurse -Filter "*.$Type" -ErrorAction SilentlyContinue) {
            $RelativeFile = $SourceFile.FullName.Substring($RootPrefix.Length)
            $RelativeStem = $RelativeFile.Substring(0, $RelativeFile.Length - $Type.Length - 1)
            if ($SeenStems.Add($RelativeStem)) { $Stems.Add($RelativeStem) }
        }
    }
    if ($Stems.Count -eq 0) { throw "Aucun fichier source existant trouve dans la zone '$($Area.Name)' pour utiliser '*'." }
    Write-Host "$($Stems.Count) nom(s) de fichier trouve(s) dans '$($Area.Name)'. Creation des compagnons manquants..." -ForegroundColor Cyan
} else {
    if ([string]::IsNullOrWhiteSpace($SubPath)) {
        $SubPath = Read-Host "Nom ou chemin du fichier a creer dans '$($Area.Name)' (ex. pages/accueil.html)"
        if ([string]::IsNullOrWhiteSpace($SubPath)) { throw 'Aucun nom de fichier indique.' }
        $SubPath = $SubPath.Trim().Replace('/', '\')
    }
    if ([System.IO.Path]::IsPathRooted($SubPath) -or $SubPath -match '(^|\\)\.\.(\\|$)' -or $SubPath -match '[<>:"|?*]') {
        throw "Nom de fichier invalide ou chemin hors projet : $SubPath"
    }
    $SubParts = @($SubPath -split '\\' | Where-Object { $_ -ne '' })
    if ($SubParts.Count -gt 1 -and $SubParts[0] -in @('html', 'scss', 'css', 'ts', 'tsx')) {
        $SubPath = [string]::Join('\', $SubParts[1..($SubParts.Count - 1)])
    }
    if ([string]::IsNullOrWhiteSpace($SubPath)) { throw "Ajoute un nom de fichier apres la zone : $Path" }

    $Extension = [System.IO.Path]::GetExtension($SubPath).ToLowerInvariant()
    $InputHasExtension = -not [string]::IsNullOrEmpty($Extension)
    $SupportedExtensions = @('.html', '.scss', '.css', '.ts', '.tsx')
    if ($Extension -and $Extension -notin $SupportedExtensions) {
        throw 'Extensions gerees par create.ps1 : .html, .scss, .css, .ts et .tsx.'
    }
    if ($Html -and $Extension -and $Extension -ne '.html') {
        throw 'Avec --html, le fichier source doit etre un fichier .html.'
    }
    if ($Html -and -not $Extension) {
        $Extension = '.html'
    } elseif (-not $Extension) {
        if ($Area.Files.html) { $Extension = '.html' }
        else {
            $AvailableTypes = @()
            foreach ($PossibleType in @('scss', 'css', 'ts', 'tsx')) {
                if ($Area.Files.$PossibleType) { $AvailableTypes += $PossibleType }
            }
            if ($AvailableTypes.Count -eq 0) { throw "Aucun type de fichier n'est configure pour '$($Area.Name)'." }
            $Extension = ".$($AvailableTypes[0])"
        }
    }
    $RequestedType = $Extension.TrimStart('.')
    if (-not $Area.Files.$RequestedType) {
        throw "Le type $Extension n'est pas configure pour '$($Area.Name)'. Ajuste config.json ou configure une autre zone."
    }

    $DirectoryPart = Split-Path -Parent $SubPath
    $FileName = Split-Path -Leaf $SubPath
    $StemName = if ($InputHasExtension) { $FileName.Substring(0, $FileName.Length - $Extension.Length) } else { $FileName }
    $Stem = if ($DirectoryPart) { Join-Path $DirectoryPart $StemName } else { $StemName }
    if ([string]::IsNullOrWhiteSpace($StemName)) { throw "Nom de fichier invalide : $Path" }
    if ($Html) {
        $HtmlSource = Join-Path (Resolve-ProjectPath ([string]$Area.Files.html)) "$Stem.html"
        if (-not (Test-Path -LiteralPath $HtmlSource -PathType Leaf)) {
            throw "Avec --html, le template source doit deja exister : $HtmlSource"
        }
    }
    $Stems.Add($Stem)
}

$Utf8WithoutBom = [System.Text.UTF8Encoding]::new($false)
$GeneratedCount = 0
$OutputTypes = if ($Html) { @('scss', 'ts') } else { @('html', 'scss', 'css', 'ts', 'tsx') }
foreach ($Stem in $Stems) {
    foreach ($Type in $OutputTypes) {
        $Root = [string]$Area.Files.$Type
        if (-not $Root) { continue }
        $OutputPath = Join-Path (Resolve-ProjectPath $Root) "$Stem.$Type"
        if (Test-Path -LiteralPath $OutputPath -PathType Leaf) {
            Write-Host "Existe deja, conserve : $($OutputPath.Substring((Get-PracticalProjectRoot).Length + 1))" -ForegroundColor Yellow
            continue
        }
        $Directory = Split-Path -Parent $OutputPath
        New-Item -ItemType Directory -Path $Directory -Force | Out-Null
        $Comment = switch ($Type) {
            'html' { "<!-- Template : $Stem.html -->`r`n" }
            'scss' { "// Styles SCSS : $Stem.scss`r`n" }
            'css' { "/* Styles CSS : $Stem.css */`r`n" }
            default { "// Script : $Stem.$Type`r`n" }
        }
        [System.IO.File]::WriteAllText($OutputPath, $Comment, $Utf8WithoutBom)
        Write-Host "Cree : $($OutputPath.Substring((Get-PracticalProjectRoot).Length + 1))" -ForegroundColor Green
        $GeneratedCount++
    }
}

if ($GeneratedCount -eq 0) { Write-Host 'Aucun fichier manquant a creer.' -ForegroundColor Yellow }
Write-Host ''
Write-Host 'Lancement de practical\all.ps1...' -ForegroundColor Cyan
$AllScript = Find-PracticalScriptPath -Name 'all.ps1' -StartPath $PSScriptRoot
if (-not $AllScript) { throw 'all.ps1 est introuvable dans le projet.' }
& $AllScript
if ($global:ScssCompileFailed -or $global:TypeScriptCompileFailed) {
    throw 'Les fichiers ont ete crees, mais une compilation configuree a echoue.'
}
