# ============================================================
# COMPILATION AUTOMATIQUE SCSS -> CSS
# Toutes les zones declarees dans config.json
# ============================================================


# ============================================================
# CONFIGURATION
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
$SassCompiler = Join-Path $ProjectRoot "node_modules\.bin\sass.cmd"
$ProjectConfig = Get-ProjectConfig
$ScssRoots = @($ProjectConfig.Areas | Where-Object { $_.Files.scss -and $_.ScssOutput } | ForEach-Object {
    [pscustomobject]@{
        Name = $_.Name.ToUpperInvariant()
        Scss = Resolve-ProjectPath $_.Files.scss
        Css = Resolve-ProjectPath $_.ScssOutput
    }
})

$script:ScssHadErrors = $false

function Get-ScssDependencyFiles {
    param (
        [string]$FilePath
    )

    $Visited = [System.Collections.Generic.HashSet[string]]::new(
        [System.StringComparer]::OrdinalIgnoreCase
    )
    $Pending = [System.Collections.Generic.Stack[string]]::new()
    $Pending.Push((Resolve-Path -LiteralPath $FilePath).Path)

    while ($Pending.Count -gt 0) {
        $CurrentFile = $Pending.Pop()

        if (-not $Visited.Add($CurrentFile)) {
            continue
        }

        # ReadAllText returns an empty string for empty partials, while
        # Get-Content -Raw can return $null and break Regex.Matches.
        $Contents = [System.IO.File]::ReadAllText($CurrentFile)
        $ImportMatches = [regex]::Matches(
            $Contents,
            '(?m)^\s*@(use|forward|import)\s+"([^"]+)"'
        )

        foreach ($ImportMatch in $ImportMatches) {
            $ImportPath = $ImportMatch.Groups[2].Value

            if ($ImportPath.StartsWith("sass:") -or $ImportPath -match '^(https?:)?//') {
                continue
            }

            $ImportBase = Join-Path (Split-Path -Parent $CurrentFile) $ImportPath
            $ImportDirectory = Split-Path -Parent $ImportBase
            $ImportName = Split-Path -Leaf $ImportBase
            $ImportExtension = [System.IO.Path]::GetExtension($ImportBase)

            if ($ImportExtension) {
                $Candidates = @(
                    $ImportBase,
                    (Join-Path $ImportDirectory "_$ImportName")
                )
            } else {
                $Candidates = @(
                    "$ImportBase.scss",
                    (Join-Path $ImportDirectory "_$ImportName.scss"),
                    "$ImportBase.sass",
                    (Join-Path $ImportDirectory "_$ImportName.sass"),
                    (Join-Path $ImportBase "_index.scss"),
                    (Join-Path $ImportBase "_index.sass")
                )
            }

            foreach ($Candidate in $Candidates) {
                if (Test-Path -LiteralPath $Candidate -PathType Leaf) {
                    $Pending.Push((Resolve-Path -LiteralPath $Candidate).Path)
                }
            }
        }
    }

    return $Visited
}


# ============================================================
# FONCTION DE COMPILATION
# ============================================================

function Compile-ScssTree {

    param (
        [string]$Name,
        [string]$ScssRoot,
        [string]$CssRoot
    )


    Write-Host ""
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host "        $Name : SCSS -> CSS" -ForegroundColor Cyan
    Write-Host "========================================" -ForegroundColor Cyan
    Write-Host ""


    # --------------------------------------------------------
    # Vérification du dossier SCSS
    # --------------------------------------------------------

    if (-not (Test-Path $ScssRoot)) {

        Write-Host "ERREUR : dossier SCSS introuvable :" -ForegroundColor Red
        Write-Host $ScssRoot -ForegroundColor Red
        Write-Host ""

        $script:ScssHadErrors = $true

        return
    }


    # --------------------------------------------------------
    # Création du dossier CSS
    # --------------------------------------------------------

    if (-not (Test-Path $CssRoot)) {

        New-Item `
            -ItemType Directory `
            -Path $CssRoot `
            -Force |
        Out-Null
    }


    # --------------------------------------------------------
    # Recherche de TOUS les fichiers .scss
    # --------------------------------------------------------

    $ScssFiles = Get-ChildItem `
        -Path $ScssRoot `
        -Filter "*.scss" `
        -Recurse `
        -File


    if ($ScssFiles.Count -eq 0) {

        Write-Host "Aucun fichier SCSS trouve." -ForegroundColor Yellow
        return
    }


    # --------------------------------------------------------
    # Compilation de chaque fichier
    # --------------------------------------------------------

    foreach ($File in $ScssFiles) {

        $ScssFile = $File.FullName


        # ----------------------------------------------------
        # Chemin relatif depuis le dossier SCSS
        # ----------------------------------------------------

        $RelativePath = $ScssFile.Substring(
            (Resolve-Path $ScssRoot).Path.Length
        ).TrimStart("\", "/")


        # ----------------------------------------------------
        # SCSS -> CSS
        # ----------------------------------------------------

        $CssRelativePath = [System.IO.Path]::ChangeExtension(
            $RelativePath,
            ".css"
        )


        # ----------------------------------------------------
        # Chemin CSS final
        # ----------------------------------------------------

        $CssFile = Join-Path `
            $CssRoot `
            $CssRelativePath


        # ----------------------------------------------------
        # Création automatique du sous-dossier CSS
        # ----------------------------------------------------

        $CssDirectory = Split-Path `
            $CssFile `
            -Parent


        if (-not (Test-Path $CssDirectory)) {

            New-Item `
                -ItemType Directory `
                -Path $CssDirectory `
                -Force |
            Out-Null
        }


        $Dependencies = Get-ScssDependencyFiles -FilePath $ScssFile
        $NewestDependencyTime = ($Dependencies | ForEach-Object {
            (Get-Item -LiteralPath $_).LastWriteTimeUtc
        } | Measure-Object -Maximum).Maximum

        if ((Test-Path -LiteralPath $CssFile -PathType Leaf) -and
            (Get-Item -LiteralPath $CssFile).LastWriteTimeUtc -gt $NewestDependencyTime) {
            Write-Host "IGNORE (deja a jour) : $RelativePath" -ForegroundColor DarkGray
            continue
        }

        # ----------------------------------------------------
        # Affichage et compilation du fichier modifie
        # ----------------------------------------------------

        Write-Host "SCSS : $RelativePath" -ForegroundColor DarkGray
        Write-Host "  -> CSS : $CssRelativePath" -ForegroundColor Green

        & $SassCompiler $ScssFile $CssFile


        # ----------------------------------------------------
        # Vérification
        # ----------------------------------------------------

        if ($LASTEXITCODE -ne 0) {

            Write-Host ""
            Write-Host "ERREUR pendant la compilation :" -ForegroundColor Red
            Write-Host $ScssFile -ForegroundColor Red
            Write-Host ""

            $script:ScssHadErrors = $true

        }
    }


    Write-Host ""
    Write-Host "Compilation $Name terminee." -ForegroundColor Green
}


# ============================================================
# COMPILATION DE TOUS LES PROJETS
# ============================================================

if ($ScssRoots.Count -eq 0) {
    Write-Host 'Compilation SCSS desactivee dans config.json.' -ForegroundColor Yellow
} elseif (-not (Test-Path -LiteralPath $SassCompiler -PathType Leaf)) {
    Write-Host "ERREUR : compilateur Sass introuvable : $SassCompiler" -ForegroundColor Red
    $script:ScssHadErrors = $true
} else {
    foreach ($Root in $ScssRoots) {
        Compile-ScssTree `
            -Name $Root.Name `
            -ScssRoot $Root.Scss `
            -CssRoot $Root.Css
    }
}

$global:ScssCompileFailed = $script:ScssHadErrors


# ============================================================
# FIN
# ============================================================

Write-Host ""
Write-Host "========================================" -ForegroundColor Cyan
Write-Host "       COMPILATION TERMINEE" -ForegroundColor Green
Write-Host "========================================" -ForegroundColor Cyan
Write-Host ""
