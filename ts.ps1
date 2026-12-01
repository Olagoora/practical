# Compilation incrementale TypeScript/TSX -> JavaScript selon config.json.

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
$ProjectConfig = Get-ProjectConfig
$TypeScriptCompiler = Join-Path $ProjectRoot 'node_modules\.bin\tsc.cmd'
$CompiledCount = 0
$SkippedCount = 0
$HadErrors = $false
$global:TypeScriptCompileFailed = $false
$Mappings = @($ProjectConfig.Areas | Where-Object { ($_.Files.ts -or $_.Files.tsx) -and $_.JavaScriptOutput })

Write-Host ''
Write-Host '========================================' -ForegroundColor Cyan
Write-Host '        TYPESCRIPT -> JAVASCRIPT' -ForegroundColor Cyan
Write-Host '========================================' -ForegroundColor Cyan
Write-Host ''

if ($Mappings.Count -eq 0) {
    Write-Host 'Compilation TypeScript desactivee dans config.json.' -ForegroundColor Yellow
} elseif (-not (Test-Path -LiteralPath $TypeScriptCompiler -PathType Leaf)) {
    Write-Host "ERREUR : compilateur TypeScript introuvable : $TypeScriptCompiler" -ForegroundColor Red
    $HadErrors = $true
} else {
    foreach ($Area in $Mappings) {
        $OutputRoot = Resolve-ProjectPath $Area.JavaScriptOutput
        $Sources = @{}
        foreach ($Extension in @('ts', 'tsx')) {
            $SourceRootRelative = [string]$Area.Files.$Extension
            if (-not $SourceRootRelative) { continue }
            $SourceRoot = Resolve-ProjectPath $SourceRootRelative
            if (-not (Test-Path -LiteralPath $SourceRoot -PathType Container)) {
                Write-Host "ERREUR : dossier source introuvable : $SourceRootRelative" -ForegroundColor Red
                $HadErrors = $true
                continue
            }
            foreach ($SourceFile in Get-ChildItem -LiteralPath $SourceRoot -Recurse -File -Filter "*.$Extension") {
                $Sources[$SourceFile.FullName] = [pscustomobject]@{ File = $SourceFile; Root = $SourceRoot; Extension = $Extension }
            }
        }

        if ($Sources.Count -eq 0) {
            Write-Host "Aucun fichier TypeScript/TSX a compiler pour $($Area.Name)." -ForegroundColor Yellow
            continue
        }

        foreach ($Source in $Sources.Values) {
            $File = $Source.File
            $RelativePath = $File.FullName.Substring($Source.Root.Length).TrimStart('\', '/')
            $OutputRelativePath = [System.IO.Path]::ChangeExtension($RelativePath, '.js')
            $OutputPath = Join-Path $OutputRoot $OutputRelativePath
            $OutputDirectory = Split-Path -Parent $OutputPath

            if ((Test-Path -LiteralPath $OutputPath -PathType Leaf) -and
                (Get-Item -LiteralPath $OutputPath).LastWriteTimeUtc -gt $File.LastWriteTimeUtc) {
                Write-Host "IGNORE (deja a jour) : $($Area.Name)/$RelativePath" -ForegroundColor DarkGray
                $SkippedCount++
                continue
            }

            if (-not (Test-Path -LiteralPath $OutputDirectory -PathType Container)) {
                New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
            }
            Write-Host "TypeScript : $($Area.Name)/$RelativePath" -ForegroundColor DarkGray
            Write-Host "  -> JavaScript : $OutputRelativePath" -ForegroundColor Green

            $Options = @($Area.TypeScriptOptions)
            if ($Options.Count -eq 0) {
                $Options = @('--ignoreConfig', '--target', 'ES2023', '--lib', 'DOM,ES2023', '--skipLibCheck', '--module', 'ESNext', '--moduleResolution', 'bundler', '--jsx', 'react-jsx')
            }
            $CompilerArguments = $Options + @('--outDir', $OutputDirectory, $File.FullName)
            & $TypeScriptCompiler @CompilerArguments
            if ($LASTEXITCODE -ne 0) {
                Write-Host "ERREUR pendant la compilation de $RelativePath." -ForegroundColor Red
                $HadErrors = $true
                continue
            }
            $CompiledCount++
        }
    }
}

Write-Host ''
Write-Host "Fichiers compiles : $CompiledCount | deja a jour : $SkippedCount" -ForegroundColor Cyan
if ($HadErrors) {
    Write-Host 'La compilation TypeScript s''est terminee avec des erreurs.' -ForegroundColor Red
    $global:TypeScriptCompileFailed = $true
} else {
    Write-Host 'Compilation TypeScript terminee.' -ForegroundColor Green
}
