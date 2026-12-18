param (
    [Parameter(Mandatory=$false)]
    [string]$TargetDir = ".\lib",

    [Parameter(Mandatory=$false)]
    [string]$OutputDir = ".\exported_sources",

    [Parameter(Mandatory=$false)]
    [string[]]$Extensions = @("*.dart", "*.yaml", "*.md"),

    [Parameter(Mandatory=$false)]
    [string[]]$ExcludeDirs = @(".git", ".dart_tool", "build", "node_modules"),

    # 個別出力したい追加ファイル（pubspec.yaml 等）
    [Parameter(Mandatory=$false)]
    [string[]]$ExtraFiles = @(".\pubspec.yaml")
)

$ResolvedTargetDir = (Resolve-Path $TargetDir).Path
$OutputFullDir = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputDir)

# 出力先フォルダの初期化
if (Test-Path $OutputFullDir) {
    Remove-Item $OutputFullDir -Recurse -Force
}
New-Item -ItemType Directory -Path $OutputFullDir -Force | Out-Null

$Utf8NoBom = New-Object System.Text.UTF8Encoding $false
$TotalFiles = 0

function Export-FileGroup {
    param (
        [string]$GroupFileName,
        [System.IO.FileInfo[]]$Files
    )

    if ($null -eq $Files -or $Files.Count -eq 0) { return }

    $OutPath = Join-Path $OutputFullDir $GroupFileName
    [System.IO.File]::WriteAllText($OutPath, "", $Utf8NoBom)

    $SortedFiles = $Files | Sort-Object FullName
    foreach ($file in $SortedFiles) {
        $RelativePath = "lib\" + $file.FullName.Substring($ResolvedTargetDir.Length).TrimStart('\', '/')
        $Header = "`r`n================================================================================`r`n" +
                  "FILE: $RelativePath`r`n" +
                  "================================================================================`r`n"
        $Content = Get-Content -Path $file.FullName -Raw -Encoding UTF8
        [System.IO.File]::AppendAllText($OutPath, ($Header + $Content + "`r`n"), $Utf8NoBom)
        $script:TotalFiles++
    }

    Write-Host "Created: $GroupFileName ($($SortedFiles.Count) files)" -ForegroundColor Cyan
}

function Filter-TargetFiles {
    param ([System.IO.FileInfo[]]$RawFiles)

    return $RawFiles | Where-Object {
        $file = $_
        $relativePath = $file.FullName.Substring($ResolvedTargetDir.Length)
        foreach ($ex in $ExcludeDirs) {
            if ($relativePath -match "(^|\\)$([regex]::Escape($ex))(\\|$)") {
                return $false
            }
        }
        foreach ($ext in $Extensions) {
            if ($file.Name -like $ext) { return $true }
        }
        return $false
    }
}

# 1. ExtraFiles（pubspec.yaml 等）の結合出力
$ValidExtras = @()
foreach ($extra in $ExtraFiles) {
    if (Test-Path $extra -PathType Leaf) {
        $ValidExtras += Get-Item $extra
    }
}
if ($ValidExtras.Count -gt 0) {
    $ExtraOutPath = Join-Path $OutputFullDir "00_extra_files.txt"
    [System.IO.File]::WriteAllText($ExtraOutPath, "", $Utf8NoBom)
    foreach ($exFile in $ValidExtras) {
        $Header = "`r`n================================================================================`r`n" +
                  "FILE: $($exFile.Name)`r`n" +
                  "================================================================================`r`n"
        $Content = Get-Content -Path $exFile.FullName -Raw -Encoding UTF8
        [System.IO.File]::AppendAllText($ExtraOutPath, ($Header + $Content + "`r`n"), $Utf8NoBom)
        $TotalFiles++
    }
    Write-Host "Created: 00_extra_files.txt ($($ValidExtras.Count) files)" -ForegroundColor Cyan
}

# 2. lib 直下のファイル（main.dart 等）
$LibRootFiles = Filter-TargetFiles (Get-ChildItem -Path $ResolvedTargetDir -File)
Export-FileGroup -GroupFileName "01_lib_root.txt" -Files $LibRootFiles

# 3. lib 配下のサブフォルダ単位で分割出力
$SubDirs = Get-ChildItem -Path $ResolvedTargetDir -Directory | Where-Object {
    $ExcludeDirs -notcontains $_.Name
}

foreach ($dir in $SubDirs) {
    if ($dir.Name -eq "features") {
        # features 配下はさらに機能フォルダ単位（accounting, attendance, year_end_tax 等）に分割
        $FeatureDirs = Get-ChildItem -Path $dir.FullName -Directory | Where-Object {
            $ExcludeDirs -notcontains $_.Name
        }
        foreach ($feat in $FeatureDirs) {
            $FeatFiles = Filter-TargetFiles (Get-ChildItem -Path $feat.FullName -Recurse -File)
            Export-FileGroup -GroupFileName "feature_$($feat.Name).txt" -Files $FeatFiles
        }
    } else {
        # core などのフォルダ単位
        $SubFiles = Filter-TargetFiles (Get-ChildItem -Path $dir.FullName -Recurse -File)
        Export-FileGroup -GroupFileName "lib_$($dir.Name).txt" -Files $SubFiles
    }
}

Write-Host "`nDone: Exported $TotalFiles files into '$OutputFullDir'." -ForegroundColor Green
