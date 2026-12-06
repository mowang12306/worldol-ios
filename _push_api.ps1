$ErrorActionPreference = 'Stop'
$env:Path = "D:\Dev\gh\bin;D:\Dev\Git\cmd;" + $env:Path
$root = 'C:\Users\lxk\Doubao\chats\2026-12-06\new-chat-4\世界OL-妄想-iOS'
$repo = 'mowang12306/worldol-ios'
$tok = (gh auth token).Trim()
$h = @{ Authorization = "token $tok"; 'User-Agent' = 'doubao'; Accept = 'application/vnd.github+json' }

$skipDirs = @('game', '.git', 'build', '.cache', 'libnode', 'WorldOL.xcodeproj')
$files = Get-ChildItem -LiteralPath $root -Recurse -File | Where-Object {
  $rel = $_.FullName.Substring($root.Length + 1)
  $top = ($rel -split '\\')[0]
  ($skipDirs -notcontains $top) -and ($rel -ne 'game.zip') -and ($rel -notlike '*.zip')
}

$ok = 0; $fail = @()
foreach ($f in $files) {
  $rel = $f.FullName.Substring($root.Length + 1)
  $apiPath = ($rel -split '\\' | ForEach-Object { [Uri]::EscapeDataString($_) }) -join '/'
  $uri = "https://api.github.com/repos/$repo/contents/$apiPath"
  $b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($f.FullName))
  $sha = $null
  try {
    $existing = Invoke-RestMethod -Uri $uri -Headers $h -Method Get -TimeoutSec 60
    $sha = $existing.sha
  } catch { }
  $payload = @{ message = "add $rel"; content = $b64; branch = 'main' }
  if ($sha) { $payload.sha = $sha }
  $body = $payload | ConvertTo-Json -Compress
  try {
    $r = Invoke-RestMethod -Uri $uri -Headers $h -Method Put -Body $body -ContentType 'application/json' -TimeoutSec 120
    $ok++
    Write-Output ("OK   {0}" -f $rel)
  } catch {
    $fail += "$rel : $($_.Exception.Message)"
    Write-Output ("FAIL {0} : {1}" -f $rel, $_.Exception.Message)
  }
}
Write-Output ("---- 成功 {0} / 失败 {1}" -f $ok, $fail.Count)