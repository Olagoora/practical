# Configuration partagee. Le fichier config.json reside a la racine du projet.
$script:PracticalToolsRoot = $PSScriptRoot

function Get-PracticalProjectRoot {
    param([string]$StartPath = $script:PracticalToolsRoot)
    if ([string]::IsNullOrWhiteSpace($StartPath)) { $StartPath = (Get-Location).Path }
    $Current = (Resolve-Path -LiteralPath $StartPath).Path
    if (Test-Path -LiteralPath $Current -PathType Leaf) { $Current = Split-Path -Parent $Current }
    $Ancestors = [System.Collections.Generic.List[string]]::new()
    while ($Current) {
        $Ancestors.Add($Current)
        $Parent = Split-Path -Parent $Current
        if (-not $Parent -or $Parent -eq $Current) { break }
        $Current = $Parent
    }

    # Une configuration pratique valide permet de retrouver la racine meme
    # si les scripts sont deplaces a plusieurs niveaux de profondeur.
    foreach ($Directory in $Ancestors) {
        $ConfigPath = Join-Path $Directory 'config.json'
        if (Test-Path -LiteralPath $ConfigPath -PathType Leaf) {
            try {
                $Config = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
                if ($Config.Version -ge 2 -and $Config.Areas) { return $Directory }
            } catch { }
        }
    }
    foreach ($Directory in $Ancestors) {
        if (Test-Path -LiteralPath (Join-Path $Directory '.git')) { return $Directory }
    }
    $RootMarkers = @('package.json', 'pyproject.toml', 'Cargo.toml', 'go.mod', 'manage.py', 'pom.xml', 'build.gradle', 'index.html')
    foreach ($Directory in $Ancestors) {
        foreach ($Marker in $RootMarkers) {
            if (Test-Path -LiteralPath (Join-Path $Directory $Marker) -PathType Leaf) { return $Directory }
        }
    }
    return $Ancestors[0]
}

function ConvertTo-ProjectRelativePath {
    param([Parameter(Mandatory = $true)][string]$Path)
    $CleanPath = $Path.Trim().Replace('/', '\')
    if ([System.IO.Path]::IsPathRooted($CleanPath) -or $CleanPath -match '(^|\\)\.\.(\\|$)') {
        throw "Le chemin doit etre relatif au projet et ne peut pas remonter au-dessus de sa racine : $Path"
    }
    return $CleanPath.Trim('\')
}

function Read-ProjectPath {
    param([string]$Prompt, [string]$Default = '')
    if ([string]::IsNullOrWhiteSpace($Default)) {
        $Answer = Read-Host "$Prompt (laisser vide pour desactiver)"
        if ([string]::IsNullOrWhiteSpace($Answer) -or $Answer.Trim() -eq '-') { return '' }
    } else {
        $Answer = Read-Host "$Prompt [$Default] (mettre - pour desactiver)"
        if ([string]::IsNullOrWhiteSpace($Answer)) { $Answer = $Default }
        if ($Answer.Trim() -eq '-') { return '' }
    }
    return ConvertTo-ProjectRelativePath -Path $Answer
}

function New-ProjectArea {
    param([int]$Index = 0)
    $DefaultName = if ($Index -eq 0) { 'site' } elseif ($Index -eq 1) { 'react' } else { "zone$($Index + 1)" }
    $Name = Read-Host "Nom/prefixe pour cette zone de fichiers [$DefaultName]"
    if ([string]::IsNullOrWhiteSpace($Name)) { $Name = $DefaultName }
    if ($Name -notmatch '^[A-Za-z0-9_-]+$') { throw "Nom de zone invalide : $Name" }

    $DefaultWebRoot = if ($Name -eq 'application') { 'app\application\templates\application' } elseif ($Name -eq 'form') { 'app\form\templates\form' } else { "src\$Name" }
    $HtmlRoot = Read-ProjectPath "Dossier des fichiers HTML de $Name" $DefaultWebRoot
    $ScssDefault = if ($Name -in @('application', 'form')) { "$DefaultWebRoot\scss" } else { "src\$Name\scss" }
    $ScssRoot = Read-ProjectPath "Dossier des fichiers SCSS de $Name" $ScssDefault
    $CssSourceRoot = Read-ProjectPath "Dossier des fichiers CSS ecrits directement (sans SCSS) de $Name"
    $CssDefault = if ($Name -eq 'application') { 'app\application\static\application\css' } elseif ($Name -eq 'form') { 'app\form\static\form\css' } else { "src\$Name\css" }
    $ScssOutputRoot = if ($ScssRoot) { Read-ProjectPath "Sortie CSS compilee depuis le SCSS de $Name" $CssDefault } else { '' }
    $TsDefault = "src\$Name"
    $TypeScriptRoot = Read-ProjectPath "Dossier des fichiers .ts de $Name" $TsDefault
    $TsxRoot = Read-ProjectPath "Dossier des fichiers .tsx (React) de $Name"
    $JsDefault = if ($Name -eq 'application') { 'app\application\static\application\js' } elseif ($Name -eq 'form') { 'app\form\static\form\js' } else { "src\$Name\js" }
    $JavaScriptOutputRoot = if ($TypeScriptRoot -or $TsxRoot) { Read-ProjectPath "Sortie JavaScript compilee depuis TypeScript de $Name" $JsDefault } else { '' }

    return [pscustomobject]@{
        Name = $Name
        Prefix = $Name
        Files = [pscustomobject]@{
            html = $HtmlRoot
            scss = $ScssRoot
            css = $CssSourceRoot
            ts = $TypeScriptRoot
            tsx = $TsxRoot
        }
        ScssOutput = $ScssOutputRoot
        JavaScriptOutput = $JavaScriptOutputRoot
        TypeScriptOptions = @('--ignoreConfig', '--target', 'ES2023', '--lib', 'DOM,ES2023', '--skipLibCheck', '--module', 'ESNext', '--moduleResolution', 'bundler', '--jsx', 'react-jsx')
    }
}

function Save-ProjectConfig {
    param([Parameter(Mandatory = $true)]$Config)
    $ConfigPath = Join-Path (Get-PracticalProjectRoot) 'config.json'
    $Json = $Config | ConvertTo-Json -Depth 10
    [System.IO.File]::WriteAllText($ConfigPath, $Json + [Environment]::NewLine, [System.Text.UTF8Encoding]::new($false))
}

function New-ProjectConfig {
    Write-Host 'Configuration generale du projet.' -ForegroundColor Cyan
    Write-Host 'Les chemins sont relatifs a la racine du projet. Entrer garde le chemin propose; - desactive un type ou une compilation.' -ForegroundColor DarkGray
    $Areas = [System.Collections.Generic.List[object]]::new()
    $Index = 0
    do {
        $Area = New-ProjectArea -Index $Index
        if (@($Areas | Where-Object { $_.Name -eq $Area.Name }).Count -gt 0) { throw "La zone '$($Area.Name)' est deja configuree." }
        $Areas.Add($Area)
        $Index++
        $More = Read-Host 'Ajouter une autre zone/dossier de projet ? (o/N)'
    } while ($More -match '^(o|oui|y|yes)$')

    return [pscustomobject]@{ Version = 2; Areas = @($Areas) }
}

function Convert-LegacyProjectConfig {
    param([Parameter(Mandatory = $true)]$Legacy)
    $Areas = foreach ($Old in $Legacy.Apps) {
        [pscustomobject]@{
            Name = $Old.Name
            Prefix = $Old.Name
            Files = [pscustomobject]@{
                html = $Old.TemplateRoot
                scss = $Old.ScssRoot
                css = ''
                ts = $Old.TypeScriptRoot
                tsx = ''
            }
            ScssOutput = $Old.CssRoot
            JavaScriptOutput = $Old.JavaScriptRoot
            TypeScriptOptions = @('--ignoreConfig', '--target', 'ES2023', '--lib', 'DOM,ES2023', '--skipLibCheck', '--module', 'ESNext', '--moduleResolution', 'bundler', '--jsx', 'react-jsx')
        }
    }
    return [pscustomobject]@{ Version = 2; Areas = @($Areas) }
}

function Get-ProjectConfig {
    $ProjectRoot = Get-PracticalProjectRoot
    $ConfigPath = Join-Path $ProjectRoot 'config.json'
    if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
        $Config = New-ProjectConfig
        Save-ProjectConfig -Config $Config
        Write-Host 'Configuration enregistree dans config.json' -ForegroundColor Green
    } else {
        try { $Config = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json }
        catch { throw "Le fichier config.json est invalide : $($_.Exception.Message)" }

        if ($Config.Version -lt 2 -or -not $Config.Areas) {
            $Config = Convert-LegacyProjectConfig -Legacy $Config
            Save-ProjectConfig -Config $Config
            Write-Host 'Ancienne configuration convertie au format general (config.json).' -ForegroundColor Green
        }
    }
    if (-not $Config.Areas -or @($Config.Areas).Count -eq 0) { throw 'La configuration ne contient aucune zone de projet.' }
    foreach ($Area in $Config.Areas) {
        if ([string]::IsNullOrWhiteSpace([string]$Area.Name) -or [string]::IsNullOrWhiteSpace([string]$Area.Prefix) -or -not $Area.Files) {
            throw 'Une zone de config.json est incomplete.'
        }
    }
    return $Config
}

function Resolve-ProjectPath {
    param([Parameter(Mandatory = $true)][string]$Path)
    return Join-Path (Get-PracticalProjectRoot) $Path
}

function Get-ConfiguredArea {
    param([Parameter(Mandatory = $true)]$Config, [Parameter(Mandatory = $true)][string]$Name)
    return @($Config.Areas | Where-Object { $_.Name -eq $Name -or $_.Prefix -eq $Name }) | Select-Object -First 1
}

function Find-PracticalScriptPath {
    param([Parameter(Mandatory = $true)][string]$Name, [string]$StartPath = $script:PracticalToolsRoot)
    $ProjectRoot = Get-PracticalProjectRoot -StartPath $StartPath
    $Preferred = @(
        (Join-Path $ProjectRoot $Name),
        (Join-Path $ProjectRoot (Join-Path 'practical' $Name)),
        (Join-Path $ProjectRoot (Join-Path 'tools\practical' $Name)),
        (Join-Path $ProjectRoot (Join-Path 'scripts\practical' $Name))
    )
    foreach ($Candidate in $Preferred) {
        if (Test-Path -LiteralPath $Candidate -PathType Leaf) { return $Candidate }
    }

    $SkipDirectoryNames = @('.git', 'node_modules', 'env', 'venv', '.venv', 'dist', 'build')
    $Pending = [System.Collections.Generic.Stack[string]]::new()
    $Pending.Push($ProjectRoot)
    while ($Pending.Count -gt 0) {
        $Directory = $Pending.Pop()
        $Candidate = Join-Path $Directory $Name
        if (Test-Path -LiteralPath $Candidate -PathType Leaf) { return $Candidate }
        foreach ($Child in Get-ChildItem -LiteralPath $Directory -Directory -Force -ErrorAction SilentlyContinue) {
            if ($Child.Name -notin $SkipDirectoryNames) { $Pending.Push($Child.FullName) }
        }
    }
    return $null
}
