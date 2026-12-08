param(
  [ValidateSet('patch', 'minor', 'major')]
  [string]$Bump = 'patch',
  [Parameter(Mandatory = $true)]
  [ValidateNotNullOrEmpty()]
  [string]$Notes
)

$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$pubspecPath = Join-Path $repoRoot 'pubspec.yaml'
$appVersionPath = Join-Path $repoRoot 'lib\core\constants\app_version.dart'
$changelogPath = Join-Path $repoRoot 'CHANGELOG.md'
$utf8NoBom = [System.Text.UTF8Encoding]::new($false)

foreach ($requiredPath in @($pubspecPath, $appVersionPath, $changelogPath)) {
  if (-not (Test-Path -LiteralPath $requiredPath)) {
    throw "Required versioning file not found: $requiredPath"
  }
}

$pubspecRaw = [System.IO.File]::ReadAllText($pubspecPath, $utf8NoBom)
if ($pubspecRaw -notmatch '(?m)^version:\s*(\d+)\.(\d+)\.(\d+)\+(\d+)(\r?)$') {
  throw "Could not parse SemVer version in $pubspecPath"
}

$major = [int]$Matches[1]
$minor = [int]$Matches[2]
$patch = [int]$Matches[3]
$build = [int]$Matches[4] + 1

switch ($Bump) {
  'major' { $major++; $minor = 0; $patch = 0 }
  'minor' { $minor++; $patch = 0 }
  'patch' { $patch++ }
}

$newSemVer = "$major.$minor.$patch"
$newFull = "$newSemVer+$build"

$pubspecUpdated = [regex]::Replace($pubspecRaw, '(?m)^version:\s*\d+\.\d+\.\d+\+\d+(\r?)$', "version: $newFull`$1", 1)
if ($pubspecUpdated -eq $pubspecRaw) {
  throw "Failed to update version in $pubspecPath"
}

$appVerRaw = [System.IO.File]::ReadAllText($appVersionPath, $utf8NoBom)
$versionPattern = "static const String version = '[^']+';"
$buildPattern = "static const int buildNumber = \d+;"
if ($appVerRaw -notmatch $versionPattern -or $appVerRaw -notmatch $buildPattern) {
  throw "Could not locate AppVersion.version or AppVersion.buildNumber in $appVersionPath"
}

$appVerUpdated = [regex]::Replace($appVerRaw, $versionPattern, "static const String version = '$newSemVer';", 1)
$appVerUpdated = [regex]::Replace($appVerUpdated, $buildPattern, "static const int buildNumber = $build;", 1)

$dateStr = Get-Date -Format 'yyyy-MM-dd'
$changelogRaw = [System.IO.File]::ReadAllText($changelogPath, $utf8NoBom).TrimEnd("`r", "`n")
$newline = if ($changelogRaw.Contains("`r`n")) { "`r`n" } else { "`n" }
$entry = "$newline$newline## [$newFull] - $dateStr$newline- $($Notes.Trim())$newline"

[System.IO.File]::WriteAllText($pubspecPath, $pubspecUpdated, $utf8NoBom)
[System.IO.File]::WriteAllText($appVersionPath, $appVerUpdated, $utf8NoBom)
[System.IO.File]::WriteAllText($changelogPath, "$changelogRaw$entry", $utf8NoBom)

Write-Host "Updated version to $newFull (display: v$newSemVer ($build))"
