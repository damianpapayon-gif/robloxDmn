# Chequeo completo del proyecto: tipos, formato, lint, build y tests.
# Uso:  powershell -ExecutionPolicy Bypass -File scripts/check.ps1

$ErrorActionPreference = 'Continue'
$env:PATH = "$env:USERPROFILE\.rokit\bin;" + $env:PATH
Set-Location (Split-Path $PSScriptRoot -Parent)

$failed = @()

function Step($name, $block) {
	Write-Host "`n=== $name ===" -ForegroundColor Cyan
	& $block
	if ($LASTEXITCODE -ne 0) { $script:failed += $name }
}

# Tipos de la API de Roblox para luau-lsp (se cachean en .luau-types/)
$typesDir = Join-Path (Get-Location) '.luau-types'
$typesFile = Join-Path $typesDir 'globalTypes.d.luau'
if (-not (Test-Path $typesFile)) {
	New-Item -ItemType Directory -Force -Path $typesDir | Out-Null
	Write-Host "Descargando definiciones de Roblox..."
	Invoke-WebRequest -Uri 'https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau' -OutFile $typesFile -UseBasicParsing
}

Step 'Formato (StyLua)' { stylua --check src tests }
Step 'Lint (Selene)' { selene src }
Step 'Sourcemap (Rojo)' { rojo sourcemap default.project.json -o sourcemap.json }
Step 'Tipos (Luau LSP)' {
	luau-lsp analyze --sourcemap=sourcemap.json --definitions="$typesFile" --base-luaurc=.luaurc --platform=roblox src
}
Step 'Build (Rojo)' { rojo build default.project.json -o build/game.rbxlx }
Step 'Tests (Lune)' { lune run tests/run }

Write-Host ''
if ($failed.Count -eq 0) {
	Write-Host 'Todo correcto.' -ForegroundColor Green
} else {
	Write-Host ("Fallaron: " + ($failed -join ', ')) -ForegroundColor Red
	exit 1
}
