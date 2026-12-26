$ErrorActionPreference = 'Stop'
$repoRoot = Split-Path -Parent $PSScriptRoot
$watchFiles = @(
  (Join-Path $repoRoot 'index.html'),
  (Join-Path $repoRoot 'Đám_cưới.html')
)
$lastHashes = @{}
$pendingSince = $null
$debounceSeconds = 3

function Get-SourceHash {
  $parts = foreach ($file in $watchFiles) {
    if (Test-Path $file) {
      (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
    }
  }
  return ($parts -join ':')
}

Write-Host 'Auto-publish is watching the HTML files. Save changes to publish them to GitHub Pages.'
$lastHash = Get-SourceHash

while ($true) {
  Start-Sleep -Seconds 2
  $currentHash = Get-SourceHash
  if ($currentHash -ne $lastHash) {
    $lastHash = $currentHash
    $pendingSince = Get-Date
    continue
  }

  if ($null -eq $pendingSince -or ((Get-Date) - $pendingSince).TotalSeconds -lt $debounceSeconds) {
    continue
  }
  $pendingSince = $null

  Push-Location $repoRoot
  try {
    & git add -- index.html 'Đám_cưới.html'
    if ($LASTEXITCODE -ne 0) { throw 'git add failed' }

    & git diff --cached --quiet -- index.html 'Đám_cưới.html'
    if ($LASTEXITCODE -eq 0) { continue }

    & git commit -m 'Auto-publish saved website changes' -- index.html 'Đám_cưới.html'
    if ($LASTEXITCODE -ne 0) { throw 'git commit failed; check Git identity or repository status' }

    & git pull --rebase origin main
    if ($LASTEXITCODE -ne 0) {
      & git rebase --abort 2>$null
      throw 'Could not rebase with origin/main; resolve Git conflicts, then save an HTML file again to retry.'
    }

    & git push origin main
    if ($LASTEXITCODE -ne 0) { throw 'git push failed; check network and GitHub credentials' }

    Write-Host "Published saved HTML changes at $(Get-Date -Format 'HH:mm:ss'). GitHub Pages will update shortly."
  } catch {
    Write-Warning $_
  } finally {
    Pop-Location
  }
}
