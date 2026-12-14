# Exports the variables of one GitHub Environment to a JSON file next to this script.
# Replace PASTE_TOKEN_HERE with your fine-grained token. Delete the token on GitHub after use.

$ErrorActionPreference = "Stop"

$token = "PASTE_TOKEN_HERE"
$repo  = "PikeElectric-KVN/pike-infra-eaas"   # use the owner shown in your browser's address bar
$env_name = "dev"   # change to dev1, qa, uat or prod

$headers = @{
  Authorization          = "Bearer $token"
  Accept                 = "application/vnd.github+json"
  "X-GitHub-Api-Version" = "2022-11-28"
}

try {
  $all = @()
  $page = 1
  do {
    $r = Invoke-RestMethod -Uri "https://api.github.com/repos/$repo/environments/$env_name/variables?per_page=30&page=$page" -Headers $headers
    Write-Host "Page $page : total_count = $($r.total_count), returned = $(@($r.variables).Count)"
    $all += @($r.variables)
    $page++
  } while ($all.Count -lt $r.total_count)
}
catch {
  Write-Host "REQUEST FAILED: $($_.Exception.Message)" -ForegroundColor Red
  if ($_.ErrorDetails) { Write-Host $_.ErrorDetails.Message -ForegroundColor Red }
  return
}

if ($all.Count -eq 0) {
  Write-Host "GitHub returned 0 variables for $repo / $env_name. No file written." -ForegroundColor Yellow
  return
}

$outFile = Join-Path $PSScriptRoot "$env_name-variables.json"
$all | Select-Object name, value | ConvertTo-Json | Out-File $outFile -Encoding utf8
Write-Host "Saved $($all.Count) variables to $outFile"
