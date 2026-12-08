$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$envPath = Join-Path $repoRoot '.env'

if (-not (Test-Path -LiteralPath $envPath)) {
  Write-Error ".env file missing at $envPath. Copy .env.example to .env first."
  exit 1
}

$envContent = Get-Content -LiteralPath $envPath -Raw
if ($envContent -notmatch '(?m)^GROQ_API_KEY=\S+' -or $envContent -match '(?m)^GROQ_API_KEY=your_groq_api_key_here\s*$') {
  Write-Warning "GROQ_API_KEY in .env is missing or placeholder; cloud vision features will be disabled."
}
if ($envContent -notmatch '(?m)^GOOGLE_MAPS_API_KEY=\S+' -or $envContent -match '(?m)^GOOGLE_MAPS_API_KEY=your_google_maps_api_key_here\s*$') {
  Write-Warning "GOOGLE_MAPS_API_KEY in .env is missing or placeholder; Google Maps SDK / Places search may fail."
}

Push-Location -LiteralPath $repoRoot
try {
  & flutter build apk --dart-define-from-file=.env @args
  if ($LASTEXITCODE -ne 0) {
    exit $LASTEXITCODE
  }
} finally {
  Pop-Location
}
