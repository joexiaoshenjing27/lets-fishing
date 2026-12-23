$ErrorActionPreference = "Stop"
$repo = "c:\Users\xiaos\Documents\※Game\lets-fishing"
$web = "$repo\build\web"
$stage = Join-Path $env:TEMP ("htf_ghpages_" + [DateTimeOffset]::UtcNow.ToUnixTimeSeconds())

Copy-Item "$repo\tools\deploy\index.html" "$web\index.html" -Force
New-Item -ItemType File -Path "$web\.nojekyll" -Force | Out-Null

# Verify every file is < 100 MB (GitHub hard limit)
Get-ChildItem $web -File | ForEach-Object {
  $mb = [math]::Round($_.Length / 1MB, 2)
  Write-Host ("  {0,-32} {1,7:N2} MB" -f $_.Name, $mb)
  if ($_.Length -ge 104857600) {
    throw "File $($_.Name) is >= 100 MB ($mb MB), cannot push to GitHub Pages!"
  }
}

New-Item -ItemType Directory -Force -Path $stage | Out-Null
Copy-Item "$web\*" $stage -Recurse -Force

Set-Location $stage
git init -b gh-pages
git config user.name "joexiaoshenjing27"
git config user.email "joexiaoshenjing27@users.noreply.github.com"
git add -A
git commit -m "deploy: How to Fish WebGL2 build (password-gated)"
git remote add origin "https://github.com/joexiaoshenjing27/lets-fishing.git"
git push -f origin gh-pages

Set-Location $repo
Remove-Item -Recurse -Force $stage -ErrorAction SilentlyContinue

# Switch GitHub Pages source to gh-pages (legacy branch deployment)
gh api -X PUT repos/joexiaoshenjing27/lets-fishing/pages -f build_type=legacy -f "source[branch]=gh-pages" -f "source[path]=/"
Write-Host "DEPLOY COMPLETE: https://joexiaoshenjing27.github.io/lets-fishing/"
