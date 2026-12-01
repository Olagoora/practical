$dryRun = $false
$planArguments = @()

foreach ($argument in $args) {
    if ($argument -eq '--dry-run') {
        $dryRun = $true
    }
    else {
        $planArguments += $argument
    }
}

if ($planArguments.Count -eq 0 -or ($planArguments.Count % 2) -ne 0) {
    Write-Host 'Usage: .\git.ps1 "chemin" "message de commit" ["chemin" "message de commit" ...] [--dry-run]'
    Write-Host 'Exemple: .\git.ps1 "app/form" "Mise a jour du formulaire" "*" "Autres changements" --dry-run'
    exit 2
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Write-Error 'Git est introuvable. Verifie son installation et le PATH.'
    exit 1
}

$repositoryRoot = (& git -C $PSScriptRoot rev-parse --show-toplevel 2>$null)
if ($LASTEXITCODE -ne 0 -or [string]::IsNullOrWhiteSpace($repositoryRoot)) {
    Write-Error 'Ce script doit etre lance depuis un depot Git.'
    exit 1
}
$repositoryRoot = $repositoryRoot.Trim()

$exitCode = 0
Push-Location -LiteralPath $repositoryRoot
try {
    if ($dryRun) {
        Write-Host 'Mode dry-run : aucune modification Git ne sera enregistree.' -ForegroundColor Yellow
    }

    for ($index = 0; $index -lt $planArguments.Count; $index += 2) {
        $path = $planArguments[$index]
        $commitMessage = $planArguments[$index + 1]

        if ([string]::IsNullOrWhiteSpace($path) -or [string]::IsNullOrWhiteSpace($commitMessage)) {
            throw 'Chaque paire doit contenir un chemin et un message de commit non vides.'
        }

        $addArguments = @('add')
        if ($dryRun) {
            $addArguments += '--dry-run'
        }
        if ($path -eq '*') {
            $addArguments += '--all'
        }
        else {
            $addArguments += @('--', $path)
        }

        Write-Host "git $($addArguments -join ' ')" -ForegroundColor Cyan
        & git @addArguments
        if ($LASTEXITCODE -ne 0) {
            throw "git add a echoue pour le chemin '$path'."
        }

        $commitArguments = @('commit')
        if ($dryRun) {
            $commitArguments += '--dry-run'
        }
        $commitArguments += @('-m', $commitMessage)

        Write-Host "git commit -m `"$commitMessage`"$(if ($dryRun) { ' --dry-run' })" -ForegroundColor Cyan
        & git @commitArguments
        if ($LASTEXITCODE -ne 0) {
            throw "git commit a echoue pour le message '$commitMessage'."
        }
    }

    $confirmation = Read-Host 'Tous les commits sont termines. Pousser vers le depot distant ? (o/N)'
    if ($confirmation -match '^(o|oui|y|yes)$') {
        $pushArguments = @('push')
        if ($dryRun) {
            $pushArguments += '--dry-run'
        }

        Write-Host "git $($pushArguments -join ' ')" -ForegroundColor Cyan
        & git @pushArguments
        if ($LASTEXITCODE -ne 0) {
            throw 'git push a echoue.'
        }
    }
    else {
        Write-Host 'Push annule.' -ForegroundColor Yellow
    }
}
catch {
    Write-Error $_
    $exitCode = 1
}
finally {
    Pop-Location
}

if ($exitCode -ne 0) {
    exit $exitCode
}
