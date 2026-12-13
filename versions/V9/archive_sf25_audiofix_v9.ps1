$ErrorActionPreference = 'Stop'
$w = Join-Path (Get-Location).Path 'work'
$root = 'D:\SF-25 Experience'
$archive = Join-Path $root 'versions\V9'
$docs = Join-Path $root 'docs'
$versionLog = Join-Path $docs 'VERSION_LOG.md'
$inventory = Join-Path $docs 'PACKAGE_INVENTORY.csv'
$backup = Join-Path $w 'archive_docs_backup_v9'
$dst = Join-Path $w 'sf25_audiofix_v9_project'
$pkg = Join-Path $w 'SF25_Experience_audiofix_v9_preview.kspkg'
$bankPkg = Join-Path $w 'v9_bank_only.kspkg'
$manifestPath = Join-Path $dst 'V9_manifest.json'
$buildManifestPath = Join-Path $dst 'build_manifest.json'
$stdoutPath = Join-Path $w 'v9_background_build_20261213_155510.stdout.log'
$stderrPath = Join-Path $w 'v9_background_build_20261213_155510.stderr.log'

function Need([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}
function Sha256([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()
}
function CopyWithTimestamp([string]$Source, [string]$DestinationDirectory) {
    Need (Test-Path -LiteralPath $Source -PathType Leaf) "Missing source: $Source"
    $sourceItem = Get-Item -LiteralPath $Source
    $sourceHash = Sha256 $Source
    $sourceBytes = [long]$sourceItem.Length
    $sourceTime = $sourceItem.LastWriteTimeUtc
    & robocopy (Split-Path -Path $Source -Parent) $DestinationDirectory (Split-Path -Path $Source -Leaf) /COPY:DAT /R:1 /W:1 /NFL /NDL /NJH /NJS /NP /NC /NS | Out-Null
    $copyExit = $LASTEXITCODE
    Need ($copyExit -le 7) "Robocopy failed for $Source with exit code $copyExit"
    $target = Join-Path $DestinationDirectory (Split-Path -Path $Source -Leaf)
    Need (Test-Path -LiteralPath $target -PathType Leaf) "Copy missing: $target"
    $targetItem = Get-Item -LiteralPath $target
    Need ([long]$targetItem.Length -eq $sourceBytes) "Byte size mismatch after copy: $Source"
    Need ((Sha256 $target) -eq $sourceHash) "SHA256 mismatch after copy: $Source"
    Need ($targetItem.LastWriteTimeUtc -eq $sourceTime) "LastWriteTimeUtc mismatch after copy: $Source"
    [pscustomobject]@{
        file = (Split-Path -Path $Source -Leaf)
        bytes = $sourceBytes
        sha256 = $sourceHash
        source_last_write_time_utc = $sourceTime.ToString('o')
        archive_last_write_time_utc = $targetItem.LastWriteTimeUtc.ToString('o')
        timestamp_identical = $true
    }
}

Write-Output 'V9 ARCHIVE PREFLIGHT'
if (Test-Path -LiteralPath $archive) { Need (@(Get-ChildItem -LiteralPath $archive -Force).Count -eq 0) 'Archive exists and is not empty; refusing overwrite' }
Need (!(Test-Path -LiteralPath $backup)) "Docs backup already exists; refusing overwrite: $backup"
foreach ($p in @($dst, $pkg, $bankPkg, $manifestPath, $buildManifestPath, $stdoutPath, $stderrPath, $versionLog, $inventory)) {
    Need (Test-Path -LiteralPath $p) "Required V9 archive input missing: $p"
}
Need (!(Select-String -LiteralPath $versionLog -Pattern '^## V9$' -Quiet -Encoding UTF8)) 'VERSION_LOG already has V9 entry'
$existingRows = Import-Csv -LiteralPath $inventory -Encoding UTF8
Need (@($existingRows | Where-Object Version -eq 'V9').Count -eq 0) 'PACKAGE_INVENTORY already has V9 entry'

$m = Get-Content -LiteralPath $manifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$bm = Get-Content -LiteralPath $buildManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
$packageHash = Sha256 $pkg
$packageBytes = [long](Get-Item -LiteralPath $pkg).Length
$expectedHash = '19CB7BA575BAA82FF4019BF22B30B1846412CF45D106287F8B24F3B950A19C39'
Need ($m.version -eq 'V9' -and $m.base_version -eq 'V8.8') 'V9 manifest identity/base mismatch'
Need ($m.package.sha256 -eq $expectedHash -and $packageHash -eq $expectedHash) 'V9 package SHA256 differs from build manifest or requested hash'
Need ($packageBytes -eq 619620843 -and [long]$m.package.bytes -eq $packageBytes) 'V9 package byte count mismatch'
Need ($m.installed -eq $false -and $m.runtime_auditioned -eq $false) 'Unexpected V9 install/runtime state in manifest'
Need ($m.roundtrip.result -eq 'PASS' -and [int]$m.roundtrip.files -eq 516 -and [int]$m.roundtrip.sha256_mismatches -eq 0) 'V9 roundtrip gate did not pass'
Need ($m.decompile.result -eq 'PASS' -and [int]$m.decompile.bank_only_pack_exit -eq 0 -and [int]$m.decompile.fmod_decompile_exit -eq 0 -and [int]$m.decompile.pcm_hash_mismatches -eq 0) 'V9 independent decompile gate did not pass'
Need ([int]$m.preserved.source_assets -eq 688 -and [int]$m.preserved.source_asset_hash_mismatches -eq 0) 'V9 source asset integrity gate did not pass'
Need ([int]$m.preserved.decoded_pcm_files -eq 687 -and [int]$m.preserved.decoded_pcm_hash_mismatches -eq 0) 'V9 PCM integrity gate did not pass'
$stdout = Get-Content -LiteralPath $stdoutPath -Raw
Need ($stdout -match 'PACKAGE=PASS BYTES=619620843 SHA256=19CB7BA575BAA82FF4019BF22B30B1846412CF45D106287F8B24F3B950A19C39') 'Final background build log does not confirm expected package hash'
Need ($stdout -match 'ROUNDTRIP=PASS FILES=516 HASH_MISMATCH=0' -and $stdout -match 'V9 BUILD COMPLETE INSTALL=FALSE') 'Final background build log is incomplete or install state unexpected'
$basePkg = 'D:\SF-25 Experience\versions\V8.8\SF25_Experience_audiofix_v8_8_preview.kspkg'
Need (Test-Path -LiteralPath $basePkg -PathType Leaf) 'V8.8 archived base package missing'
$baseHash = Sha256 $basePkg
Need ($baseHash -eq $m.source_preview_sha256) 'V8.8 archived base package does not match V9 base hash'
Write-Output "PREFLIGHT=PASS PACKAGE_BYTES=$packageBytes PACKAGE_SHA256=$packageHash BASE_SHA256=$baseHash ROUNDTRIP=516/0 DECOMPILE=PASS INSTALL=FALSE"

$payload = Join-Path $dst '_package_payload'
$payloadBank = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
$payloadStrings = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
Need ((Sha256 $payloadBank) -eq $m.package.bank_sha256) 'V9 master_bank.bank SHA256 differs from manifest'
Need ((Sha256 $payloadStrings) -eq $m.preserved.strings_bank_sha256) 'V9 strings.bank SHA256 differs from manifest'

$items = [System.Collections.Generic.List[object]]::new()
function AddItem([string]$Source, [string]$Name) {
    $items.Add([pscustomobject]@{ Source = $Source; Name = $Name })
}
AddItem $pkg 'SF25_Experience_audiofix_v9_preview.kspkg'
AddItem $bankPkg 'v9_bank_only.kspkg'
AddItem $payloadBank 'master_bank.bank'
AddItem $payloadStrings 'master_bank.strings.bank'
AddItem (Join-Path $dst 'master_bank.fspro') 'master_bank.fspro'
foreach ($name in @(
    'V9_manifest.json','build_manifest.json','changes.json','README.md',
    'V9_verified_report_zh-TW.md','V9_gate_table_zh-TW.md','build_log.txt',
    'payload_file_hashes.csv','roundtrip_file_hashes.csv','roundtrip_report.json',
    'source_metadata_diff.csv','compiled_metadata_diff.csv','V9_curve_dedup_summary.csv',
    'fmodbank_build.log','pack.log','unpack.log','bank_only_pack.log','bank_decompile.log',
    'engine_int_event_source_v8_8.xml','engine_ext_event_source_v8_8.xml',
    'engine_int_event_source_v9.xml','engine_ext_event_source_v9.xml',
    'engine_int_event_decompiled_v8_8.xml','engine_ext_event_decompiled_v8_8.xml',
    'engine_int_event_decompiled_v9.xml','engine_ext_event_decompiled_v9.xml'
)) {
    AddItem (Join-Path $dst $name) $name
}
AddItem (Join-Path $w 'build_sf25_audiofix_v9.ps1') 'build_sf25_audiofix_v9.ps1'
AddItem (Join-Path $w 'resume_sf25_audiofix_v9_after_dedup.ps1') 'resume_sf25_audiofix_v9_after_dedup.ps1'
AddItem (Join-Path $w 'analyze_v9_curve_dedup.ps1') 'analyze_v9_curve_dedup.ps1'
AddItem $stdoutPath 'v9_background_build_20261213_155510.stdout.log'
AddItem $stderrPath 'v9_background_build_20261213_155510.stderr.log'
$archiveScriptSource = Join-Path $w 'archive_sf25_audiofix_v9.ps1'
AddItem $archiveScriptSource 'archive_sf25_audiofix_v9.ps1'
Need ($items.Count -eq (@($items.Name | Select-Object -Unique)).Count) 'Duplicate archive filenames found'
foreach ($it in $items) {
    Need (Test-Path -LiteralPath $it.Source -PathType Leaf) "Archive source missing: $($it.Source)"
}
Write-Output "ARCHIVE_INPUTS=PASS ITEMS=$($items.Count)"

if (-not (Test-Path -LiteralPath $archive)) { New-Item -ItemType Directory -Path $archive | Out-Null }
$copyRows = [System.Collections.Generic.List[object]]::new()
foreach ($it in $items) {
    $row = CopyWithTimestamp $it.Source $archive
    Need ($row.file -eq $it.Name) "Archive file naming mismatch for $($it.Source)"
    $copyRows.Add($row)
}
$archivePackage = Join-Path $archive 'SF25_Experience_audiofix_v9_preview.kspkg'
$archivePackageItem = Get-Item -LiteralPath $archivePackage
$sourcePackageItem = Get-Item -LiteralPath $pkg
Need ((Sha256 $archivePackage) -eq $packageHash) 'Archived V9 package hash mismatch'
Need ([long]$archivePackageItem.Length -eq $packageBytes) 'Archived V9 package byte count mismatch'
Need ($archivePackageItem.LastWriteTimeUtc -eq $sourcePackageItem.LastWriteTimeUtc) 'Archived V9 package timestamp mismatch'

$archiveManifest = [ordered]@{
    version = 'V9'
    base_version = 'V8.8'
    archived_at_local = (Get-Date).ToString('o')
    package = [ordered]@{
        file = 'SF25_Experience_audiofix_v9_preview.kspkg'
        bytes = $packageBytes
        sha256 = $packageHash
        source_last_write_time_utc = $sourcePackageItem.LastWriteTimeUtc.ToString('o')
        archive_last_write_time_utc = $archivePackageItem.LastWriteTimeUtc.ToString('o')
        timestamp_identical = $true
    }
    base = [ordered]@{
        file = 'V8.8/SF25_Experience_audiofix_v8_8_preview.kspkg'
        bytes = [long](Get-Item -LiteralPath $basePkg).Length
        sha256 = $baseHash
    }
    changes = [ordered]@{
        scope = 'Exact semantic AutomationCurve deduplication in engine_int and engine_ext Event metadata'
        engine_int = [ordered]@{
            curves = '3097->723'
            curves_removed = 2374
            points = '97214->32807'
            unreferenced_points_removed = 64407
            automators = 1590
            shared_curve_objects = 250
        }
        engine_ext = [ordered]@{
            curves = '278->104'
            curves_removed = 174
            points = '11048->4630'
            unreferenced_points_removed = 6418
            automators = 212
            shared_curve_objects = 100
        }
        source_metadata_changed_files = 2
        compiled_metadata_changed_files = 2
        runtime_parameters_changed = 0
        assets_changed = 0
    }
    verification = [ordered]@{
        source_assets = 688
        source_asset_hash_mismatches = 0
        decoded_pcm_files = 687
        decoded_pcm_hash_mismatches = 0
        automator_semantics_identical = $true
        non_automation_objects_identical = $true
        payload_files = 516
        payload_changed_file = 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
        strings_bank_sha256 = $m.preserved.strings_bank_sha256
        aceconv_roundtrip_files = 516
        aceconv_roundtrip_added = 0
        aceconv_roundtrip_removed = 0
        aceconv_roundtrip_hash_mismatches = 0
        bank_only_pack_exit = 0
        fmod_decompile_exit = 0
        conflicting_duplicate_definitions = 0
        curves_unique_after_decompile = $true
    }
    files = @($copyRows | Sort-Object file)
    installed = $false
    runtime_auditioned = $false
} 
$archiveManifestPath = Join-Path $archive 'archive_manifest.json'
$archiveManifest | ConvertTo-Json -Depth 16 | Set-Content -LiteralPath $archiveManifestPath -Encoding UTF8

$sumLines = @(
    foreach ($f in Get-ChildItem -LiteralPath $archive -File | Where-Object Name -ne 'SHA256SUMS.txt' | Sort-Object Name) {
        (Sha256 $f.FullName) + '  ' + $f.Name
    }
)
[IO.File]::WriteAllLines((Join-Path $archive 'SHA256SUMS.txt'), $sumLines, [Text.Encoding]::ASCII)

$sumFailures = [System.Collections.Generic.List[string]]::new()
foreach ($line in Get-Content -LiteralPath (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII) {
    Need ($line -match '^([A-Fa-f0-9]{64})  (.+)$') 'Malformed SHA256SUMS entry'
    $expected = $Matches[1].ToUpperInvariant()
    $file = Join-Path $archive $Matches[2]
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) {
        $sumFailures.Add("MISSING:$($Matches[2])")
    } elseif ((Sha256 $file) -ne $expected) {
        $sumFailures.Add("HASH:$($Matches[2])")
    }
}
Need ($sumFailures.Count -eq 0) ('SHA256SUMS verification failed: ' + ($sumFailures -join ', '))
Need ((Get-Content -LiteralPath (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII).Count -eq ($items.Count + 1)) 'Unexpected SHA256SUMS entry count'

$archiveManifestRead = Get-Content -LiteralPath $archiveManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json
Need ($archiveManifestRead.version -eq 'V9' -and $archiveManifestRead.package.sha256 -eq $packageHash) 'Archive manifest identity/hash check failed'
foreach ($it in $items) {
    $sourceHash = Sha256 $it.Source
    $archiveFile = Join-Path $archive $it.Name
    Need ((Sha256 $archiveFile) -eq $sourceHash) "Source/archive SHA256 mismatch: $($it.Name)"
    Need ((Get-Item -LiteralPath $archiveFile).LastWriteTimeUtc -eq (Get-Item -LiteralPath $it.Source).LastWriteTimeUtc) "Source/archive timestamp mismatch: $($it.Name)"
}
Write-Output "ARCHIVE_COPY=PASS FILES=$($items.Count) PACKAGE_TIMESTAMP_MATCH=TRUE"
Write-Output "SHA256SUMS=PASS ENTRIES=$($items.Count + 1) FAILURES=0"

Write-Output 'UPDATE VERSION REGISTRY'
New-Item -ItemType Directory -Path $backup | Out-Null
CopyWithTimestamp $versionLog $backup | Out-Null
CopyWithTimestamp $inventory $backup | Out-Null
$versionLogBackup = Join-Path $backup 'VERSION_LOG.md'
$inventoryBackup = Join-Path $backup 'PACKAGE_INVENTORY.csv'
Need (Test-Path -LiteralPath $versionLogBackup) 'VERSION_LOG backup missing'
Need (Test-Path -LiteralPath $inventoryBackup) 'PACKAGE_INVENTORY backup missing'
Need ((Sha256 $versionLogBackup) -eq (Sha256 $versionLog)) 'VERSION_LOG backup hash mismatch'
Need ((Sha256 $inventoryBackup) -eq (Sha256 $inventory)) 'PACKAGE_INVENTORY backup hash mismatch'

$logAppend = @(
    ''
    '## V9'
    ''
    '**日期：** 2026-12-13（Asia/Taipei）'
    '**基底：** V8.8 Preview；封存基底 SHA-256 04853E6EE8C3E74712A51388A603A74FA9B0EC95B658E3F7A20C16DA96D0CCA4。'
    '**套件：** SF25_Experience_audiofix_v9_preview.kspkg'
    '**大小：** 619,620,843 bytes。'
    '**SHA-256：** 19CB7BA575BAA82FF4019BF22B30B1846412CF45D106287F8B24F3B950A19C39。'
    '**封存：** versions/V9/；來源與封存副本 SHA-256、bytes、LastWriteTimeUtc 完全一致；SHA256SUMS.txt 全數通過。'
    '**狀態：** 已封存 Preview，未安裝；尚未進行遊戲內播放或 A/B 聽感測試。'
    ''
    '### 修改'
    ''
    '- 只對 engine_int 與 engine_ext Event metadata 中語意完全相同的 AutomationCurve 執行去重；source metadata 與 compiled metadata 各只有兩個對應 Event XML 改變。'
    '- engine_int：曲線 3,097→723，移除 2,374；AutomationPoint 97,214→32,807，移除 64,407 個無引用重複點；1,590 個 Automator 的解析後曲線語意維持一致，共用曲線物件 250 組。'
    '- engine_ext：曲線 278→104，移除 174；AutomationPoint 11,048→4,630，移除 6,418 個無引用重複點；212 個 Automator 的解析後曲線語意維持一致，共用曲線物件 100 組。'
    '- 非自動化物件簽章保持一致；不同內容的重複 GUID 定義為 0。'
    '- 688 個 source assets 與 687 個解碼 PCM 的 SHA-256 全部相同。'
    '- Package payload 516 個檔案只有 master_bank.bank 改變；master_bank.strings.bank 保持一致。'
    '- aceconv roundtrip 516 個檔案，added 0、removed 0、SHA-256 mismatch 0；獨立 bank-only pack/decompile exit 0/0。'
    ''
    '### 尚待執行期驗證'
    ''
    '- 尚未安裝；遊戲內播放、事件觸發、Profiler 與 A/B 聽感尚未驗證。'
    '- 共享 AutomationCurve 已通過建置與獨立反編譯結構檢查；遊戲 runtime 對共用引用的實際行為仍待測試。'
)
[IO.File]::AppendAllText($versionLog, ($logAppend -join [Environment]::NewLine) + [Environment]::NewLine, (New-Object Text.UTF8Encoding($false)))

$row = '"V9","versions/V9/SF25_Experience_audiofix_v9_preview.kspkg","' + $packageBytes + '","' + $packageHash + '","work\SF25_Experience_audiofix_v9_preview.kspkg","' + $packageHash + '","PASS","V8.8 base; 516-file aceconv roundtrip and independent FMOD bank-only pack/decompile PASS; 688 source assets and 687 decoded PCM hashes unchanged; 2 engine Event XML AutomationCurve deduplication; runtime audition pending; not installed."'
[IO.File]::AppendAllText($inventory, [Environment]::NewLine + $row + [Environment]::NewLine, (New-Object Text.UTF8Encoding($false)))

$finalRows = Import-Csv -LiteralPath $inventory -Encoding UTF8
$v9Rows = @($finalRows | Where-Object Version -eq 'V9')
Need ($v9Rows.Count -eq 1) 'V9 inventory entry count is not exactly one'
Need ($v9Rows[0].Verification -eq 'PASS' -and $v9Rows[0].SHA256 -eq $packageHash -and [long]$v9Rows[0].Bytes -eq $packageBytes) 'V9 inventory entry verification failed'
Need (Select-String -LiteralPath $versionLog -Pattern '^## V9$' -Quiet -Encoding UTF8) 'V9 section missing from VERSION_LOG'
Need ((Sha256 $archivePackage) -eq $v9Rows[0].SHA256) 'Inventory SHA256 differs from archived package'

Write-Output "VERSION_LOG=UPDATED V9_ENTRY=PASS"
Write-Output "PACKAGE_INVENTORY=UPDATED V9_ROWS=$($v9Rows.Count) HASH=PASS"
Write-Output "DOC_BACKUP=PASS PATH=$backup"
Write-Output 'V9 ARCHIVE COMPLETE'


