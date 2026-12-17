param (
    [Parameter(Mandatory=$false)]
    [string]$TargetDir = ".\lib",

    [Parameter(Mandatory=$false)]
    [string]$OutputFile = ".\soho_life_all_sources.txt",

    [Parameter(Mandatory=$false)]
    [string[]]$Extensions = @("*.dart", "*.yaml", "*.md"),

    [Parameter(Mandatory=$false)]
    [string[]]$ExcludeDirs = @(".git", ".dart_tool", "build", "node_modules"),

    # 追加で個別結合したいファイルパスのリスト
    [Parameter(Mandatory=$false)]
    [string[]]$ExtraFiles = @(".\pubspec.yaml")
)

$ResolvedTargetDir = (Resolve-Path $TargetDir).Path
$OutputFullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputFile)

if (Test-Path $OutputFullPath) {
    Remove-Item $OutputFullPath -Force
}

$Utf8NoBom = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText($OutputFullPath, "", $Utf8NoBom)

# 1. ExtraFiles（pubspec.yaml 等）の結合処理
$Count = 0
foreach ($extra in $ExtraFiles) {
    if (Test-Path $extra -PathType Leaf) {
        $ResolvedExtra = (Resolve-Path $extra).Path
        if ($ResolvedExtra -eq $OutputFullPath) { continue }

        $FileName = Split-Path $ResolvedExtra -Leaf
        $Header = "`r`n================================================================================`r`n" +
                  "FILE: $FileName`r`n" +
                  "================================================================================`r`n"
        $Content = Get-Content -Path $ResolvedExtra -Raw -Encoding UTF8
        [System.IO.File]::AppendAllText($OutputFullPath, ($Header + $Content + "`r`n"), $Utf8NoBom)
        $Count++
    }
}

# 2. TargetDir（lib配下）の再帰検索と結合処理
$Files = Get-ChildItem -Path $ResolvedTargetDir -Recurse -File | Where-Object {
    $file = $_
    if ($file.FullName -eq $OutputFullPath) { return $false }

    $relativePath = $file.FullName.Substring($ResolvedTargetDir.Length)
    foreach ($ex in $ExcludeDirs) {
        if ($relativePath -match "(^|\\)$([regex]::Escape($ex))(\\|$)") {
            return $false
        }
    }

    $matched = $false
    foreach ($ext in $Extensions) {
        if ($file.Name -like $ext) {
            $matched = $true
            break
        }
    }
    return $matched
}

foreach ($file in $Files) {
    $RelativePath = "lib\" + $file.FullName.Substring($ResolvedTargetDir.Length).TrimStart('\', '/')
    $Header = "`r`n================================================================================`r`n" +
              "FILE: $RelativePath`r`n" +
              "================================================================================`r`n"
    $Content = Get-Content -Path $file.FullName -Raw -Encoding UTF8
    [System.IO.File]::AppendAllText($OutputFullPath, ($Header + $Content + "`r`n"), $Utf8NoBom)
    $Count++
}

Write-Host "Done: Merged $Count files into '$OutputFullPath'." -ForegroundColor Green
