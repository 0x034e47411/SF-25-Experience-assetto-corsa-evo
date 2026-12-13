$ErrorActionPreference = 'Stop'
$work = Join-Path (Get-Location).Path 'work'
$root = 'D:\SF-25 Experience'
$docs = Join-Path $root 'docs'
$archive = Join-Path $root 'versions\V8.7'
$backup = Join-Path $work 'archive_docs_backup_v8_7'
$src = Join-Path $work 'sf25_audiofix_v8_6_project'
$dst = Join-Path $work 'sf25_audiofix_v8_7_project'
$srcDec = Join-Path $work 'v8_6_bank_decompiled'
$dec = Join-Path $work 'v8_7_bank_decompiled'
$pkg = Join-Path $work 'SF25_Experience_audiofix_v8_7_preview.kspkg'
$bankOnlyPkg = Join-Path $work 'v8_7_bank_only.kspkg'
$versionLog = Join-Path $docs 'VERSION_LOG.md'
$inventory = Join-Path $docs 'PACKAGE_INVENTORY.csv'
$txFile = '{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$gearFile = '{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$txRel = 'metadata\Event\' + $txFile
$gearRel = 'metadata\Event\' + $gearFile
function Need([bool]$ok,[string]$msg){if(-not $ok){throw $msg}}
function Sha256([string]$path){(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant()}
Write-Output 'V8.7 ARCHIVE PREFLIGHT'
foreach($path in @($dst,$dec,$src,$srcDec,$pkg,$bankOnlyPkg,$versionLog,$inventory)) {
    Need (Test-Path -LiteralPath $path) "Required archive input missing: $path"
}
Need (-not (Test-Path -LiteralPath $archive)) 'V8.7 archive already exists; refusing overwrite.'
Need (-not (Test-Path -LiteralPath $backup)) 'V8.7 documentation backup already exists.'
Need (-not (Select-String -LiteralPath $versionLog -Pattern '^## V8\.7$' -Quiet)) 'V8.7 VERSION_LOG entry already exists.'
$existingRows = Import-Csv -LiteralPath $inventory
Need (@($existingRows | Where-Object Version -eq 'V8.7').Count -eq 0) 'V8.7 inventory row already exists.'
$manifest = Get-Content -LiteralPath (Join-Path $dst 'V8.7_manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$packageHash = Sha256 $pkg
$packageBytes = (Get-Item -LiteralPath $pkg).Length
Need ($manifest.version -eq 'V8.7' -and $manifest.base_version -eq 'V8.6') 'V8.7 manifest identity invalid.'
Need ($manifest.package.sha256 -eq $packageHash -and [long]$manifest.package.bytes -eq $packageBytes) 'V8.7 package does not match build manifest.'
Need ($manifest.installed -eq $false) 'V8.7 manifest indicates it was installed.'
Need ($packageHash -eq '16E469147BF6552AE929FE4CED6D3B5D34615FDEE81213403E85609BCC7DEF1A') 'V8.7 package hash differs from verified build.'
Need ($packageBytes -eq 619661611) 'V8.7 package size differs from verified build.'
$baseArchive = Join-Path $root 'versions\V8.6'
$basePackage = Join-Path $baseArchive 'SF25_Experience_audiofix_v8_6_preview.kspkg'
Need ((Sha256 $basePackage) -eq $manifest.source_preview_sha256) 'Archived V8.6 base package changed.'
$payload = Join-Path $dst '_package_payload'
$payloadBank = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
$payloadStrings = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
$items = @(
    [pscustomobject]@{Source=$pkg;Name=(Split-Path -Leaf $pkg)},
    [pscustomobject]@{Source=$bankOnlyPkg;Name='v8_7_bank_only.kspkg'},
    [pscustomobject]@{Source=(Join-Path $dst 'master_bank.fspro');Name='master_bank.fspro'},
    [pscustomobject]@{Source=$payloadBank;Name='master_bank.bank'},
    [pscustomobject]@{Source=$payloadStrings;Name='master_bank.strings.bank'},
    [pscustomobject]@{Source=(Join-Path $dst 'V8.7_manifest.json');Name='V8.7_manifest.json'},
    [pscustomobject]@{Source=(Join-Path $dst 'build_manifest.json');Name='build_manifest.json'},
    [pscustomobject]@{Source=(Join-Path $dst 'changes.json');Name='changes.json'},
    [pscustomobject]@{Source=(Join-Path $dst 'README.md');Name='README.md'},
    [pscustomobject]@{Source=(Join-Path $dst 'V8.7_verified_report_zh-TW.md');Name='V8.7_verified_report_zh-TW.md'},
    [pscustomobject]@{Source=(Join-Path $dst 'V8.7_gate_table_zh-TW.md');Name='V8.7_gate_table_zh-TW.md'},
    [pscustomobject]@{Source=(Join-Path $dst 'build_log.txt');Name='build_log.txt'},
    [pscustomobject]@{Source=(Join-Path $dst 'payload_file_hashes.csv');Name='payload_file_hashes.csv'},
    [pscustomobject]@{Source=(Join-Path $dst 'roundtrip_file_hashes.csv');Name='roundtrip_file_hashes.csv'},
    [pscustomobject]@{Source=(Join-Path $dst 'roundtrip_report.json');Name='roundtrip_report.json'},
    [pscustomobject]@{Source=(Join-Path $dst 'compiled_metadata_diff.csv');Name='compiled_metadata_diff.csv'},
    [pscustomobject]@{Source=(Join-Path $dst 'fmodbank_build.log');Name='fmodbank_build.log'},
    [pscustomobject]@{Source=(Join-Path $dst 'pack.log');Name='pack.log'},
    [pscustomobject]@{Source=(Join-Path $dst 'unpack.log');Name='unpack.log'},
    [pscustomobject]@{Source=(Join-Path $dst 'bank_only_pack.log');Name='bank_only_pack.log'},
    [pscustomobject]@{Source=(Join-Path $dst 'bank_decompile.log');Name='bank_decompile.log'},
    [pscustomobject]@{Source=(Join-Path $src $txRel);Name='transmission_event_source_v8_6.xml'},
    [pscustomobject]@{Source=(Join-Path $dst $txRel);Name='transmission_event_source_v8_7.xml'},
    [pscustomobject]@{Source=(Join-Path $srcDec $txRel);Name='transmission_event_decompiled_v8_6.xml'},
    [pscustomobject]@{Source=(Join-Path $dec $txRel);Name='transmission_event_decompiled_v8_7.xml'},
    [pscustomobject]@{Source=(Join-Path $src $gearRel);Name='gearbox_event_source_v8_6.xml'},
    [pscustomobject]@{Source=(Join-Path $dst $gearRel);Name='gearbox_event_source_v8_7.xml'},
    [pscustomobject]@{Source=(Join-Path $srcDec $gearRel);Name='gearbox_event_decompiled_v8_6.xml'},
    [pscustomobject]@{Source=(Join-Path $dec $gearRel);Name='gearbox_event_decompiled_v8_7.xml'},
    [pscustomobject]@{Source=(Join-Path $work 'build_sf25_audiofix_v8_7.ps1');Name='build_sf25_audiofix_v8_7.ps1'},
    [pscustomobject]@{Source=(Join-Path $work 'archive_sf25_audiofix_v8_7.ps1');Name='archive_sf25_audiofix_v8_7.ps1'}
)
foreach($item in $items){Need (Test-Path -LiteralPath $item.Source) "Archive source missing: $($item.Source)"}
Need ((Sha256 $payloadStrings) -eq $manifest.preserved.strings_bank_sha256) 'V8.7 strings.bank hash differs from manifest.'
Need ((Sha256 $payloadBank) -eq $manifest.package.bank_sha256) 'V8.7 master_bank.bank hash differs from manifest.'
Write-Output "ARCHIVE_INPUTS=PASS PACKAGE_BYTES=$packageBytes PACKAGE_SHA256=$packageHash ITEMS=$($items.Count)"

New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item -LiteralPath $versionLog -Destination (Join-Path $backup 'VERSION_LOG_before_V8.7.md')
Copy-Item -LiteralPath $inventory -Destination (Join-Path $backup 'PACKAGE_INVENTORY_before_V8.7.csv')
New-Item -ItemType Directory -Path $archive | Out-Null
foreach($item in $items){Copy-Item -LiteralPath $item.Source -Destination (Join-Path $archive $item.Name)}
$sourceTime = (Get-Item -LiteralPath $pkg).LastWriteTimeUtc
$archivePackage = Join-Path $archive (Split-Path -Leaf $pkg)
$archiveFile = Get-Item -LiteralPath $archivePackage
if($archiveFile.LastWriteTimeUtc -ne $sourceTime){$archiveFile.LastWriteTimeUtc = $sourceTime}
$archiveHash = Sha256 $archivePackage
$archiveBytes = (Get-Item -LiteralPath $archivePackage).Length
$archiveTime = (Get-Item -LiteralPath $archivePackage).LastWriteTimeUtc
Need ($archiveHash -eq $packageHash -and $archiveBytes -eq $packageBytes) 'V8.7 archived package hash or size mismatch.'
Need ($archiveTime -eq $sourceTime) 'V8.7 archived package timestamp mismatch.'
$archiveRows = foreach($file in Get-ChildItem -LiteralPath $archive -File | Sort-Object Name) {
    [pscustomobject]@{file=$file.Name;bytes=$file.Length;sha256=(Sha256 $file.FullName)}
}
[ordered]@{
    version='V8.7'
    base_version='V8.6'
    package=[ordered]@{
        file=(Split-Path -Leaf $pkg)
        bytes=$packageBytes
        sha256=$packageHash
        source_last_write_time_utc=$sourceTime.ToString('o')
        archive_last_write_time_utc=$archiveTime.ToString('o')
        timestamp_identical=$true
    }
    files=$archiveRows
    verification=[ordered]@{
        aceconv_roundtrip_files=516
        aceconv_roundtrip_hash_mismatches=0
        bank_only_pack_exit=0
        fmod_decompile_exit=0
        compiled_metadata_differences=1
        decoded_pcm_files=687
        decoded_pcm_hash_mismatches=0
        transmission_master_curve='0:-80,110:-80,150:0,300:0,330:-3,360:-9,390:-18,410:-30'
        gearbox_group_volume_db=-80
    }
    installed=$false
    runtime_auditioned=$false
} | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$sumLines = foreach($file in Get-ChildItem -LiteralPath $archive -File | Where-Object Name -ne 'SHA256SUMS.txt' | Sort-Object Name) {
    (Sha256 $file.FullName) + '  ' + $file.Name
}
$sumLines | Set-Content -LiteralPath (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII
$sumFailures = @()
foreach($line in Get-Content -LiteralPath (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII) {
    Need ($line -match '^([A-Fa-f0-9]{64})  (.+)$') 'Malformed V8.7 SHA256SUMS entry.'
    $entryName = $Matches[2]
    $expectedHash = $Matches[1].ToUpperInvariant()
    $filePath = Join-Path $archive $entryName
    if (-not (Test-Path -LiteralPath $filePath)) { $sumFailures += $entryName; continue }
    if ((Sha256 $filePath) -ne $expectedHash) { $sumFailures += $entryName }
}
Need ($sumFailures.Count -eq 0) "V8.7 SHA256SUMS verification failed: $($sumFailures -join ',')."
foreach($item in $items) {
    $target = Join-Path $archive $item.Name
    Need ((Sha256 $item.Source) -eq (Sha256 $target)) "Archived file differs from source: $($item.Name)"
}
Need ((Get-Item -LiteralPath $pkg).LastWriteTimeUtc -eq (Get-Item -LiteralPath $archivePackage).LastWriteTimeUtc) 'V8.7 source/archive package timestamp changed.'
Write-Output 'V8.7 ARCHIVE COPY AND CHECKSUMS PASS'
Write-Output "ARCHIVE=$archive"
Write-Output "ARCHIVED_ITEMS=$($items.Count + 2)"
Write-Output "SHA256SUMS_ENTRIES=$($sumLines.Count) FAILURES=0"
Write-Output "PACKAGE_BYTES=$packageBytes"
Write-Output "PACKAGE_SHA256=$packageHash"
Write-Output 'PACKAGE_TIMESTAMP_MATCH=TRUE'

Write-Output 'UPDATE VERSION LOG AND PACKAGE INVENTORY'
$appendLines = @(
    ''
    '## V8.7'
    ''
    '**日期：** 2026-12-13（Asia/Taipei）'
    '**基底：** V8.6 Preview；封存基底 SHA-256 1E737E39B7F65CB96C405CB47503D35D81CCB443ACD897D98045B19DA5CD20D2。'
    '**套件：** SF25_Experience_audiofix_v8_7_preview.kspkg'
    '**大小：** 619,661,611 bytes。'
    '**SHA-256：** 16E469147BF6552AE929FE4CED6D3B5D34615FDEE81213403E85609BCC7DEF1A。'
    '**封存：** versions/V8.7/；套件來源與封存副本 SHA-256、bytes、LastWriteTimeUtc 一致；SHA256SUMS.txt 全數通過。'
    '**狀態：** 已封存，未安裝；未執行遊戲內播放或 A/B 聽感測試。'
    ''
    '### 修改'
    ''
    '- Transmission Master volume 曲線第二個既有控制點由 70:-20 改為 110:-80；曲線仍為八點：0:-80、110:-80、150:0、300:0、330:-3、360:-9、390:-18、410:-30。'
    '- 300 以上衰減節點完整保留；Gearbox EventMixerGroup.volume 維持 -80 dB。'
    '- Source metadata 與獨立反編譯後的 Compiled metadata 都只有 Transmission Event XML 一份改變；Gearbox Event XML 完全相同。'
    '- 688 個 source assets 雜湊相同；687 個解碼 PCM 雜湊全部相同；master_bank.strings.bank 與 V8.6 相同。'
    '- aceconv roundtrip 516 個檔案，added 0、removed 0、SHA-256 mismatch 0；Bank-only pack/decompile 通過。'
    ''
    '### 尚待執行期驗證'
    ''
    '- 尚未安裝；音量實際輸入單位及遊戲內 A/B 聽感待驗證。'
)
$appendText = ($appendLines -join [Environment]::NewLine) + [Environment]::NewLine
[IO.File]::AppendAllText($versionLog,$appendText,(New-Object Text.UTF8Encoding($false)))
$csvRow = '"V8.7","versions/V8.7/SF25_Experience_audiofix_v8_7_preview.kspkg","619661611","16E469147BF6552AE929FE4CED6D3B5D34615FDEE81213403E85609BCC7DEF1A","work\SF25_Experience_audiofix_v8_7_preview.kspkg","16E469147BF6552AE929FE4CED6D3B5D34615FDEE81213403E85609BCC7DEF1A","PASS","Preview package SHA-256 and timestamp match archive; 516-file aceconv roundtrip and independent FMOD decompile PASS; not installed."'
[IO.File]::AppendAllText($inventory,[Environment]::NewLine+$csvRow+[Environment]::NewLine,(New-Object Text.UTF8Encoding($false)))
$rowsAfter = Import-Csv -LiteralPath $inventory
$v87Rows = @($rowsAfter | Where-Object Version -eq 'V8.7')
Need ($v87Rows.Count -eq 1 -and $v87Rows[0].Verification -eq 'PASS') 'V8.7 inventory row verification failed.'
Need (Select-String -LiteralPath $versionLog -Pattern '^## V8\.7$' -Quiet) 'V8.7 VERSION_LOG section missing.'
Write-Output 'VERSION_LOG=UPDATED INVENTORY=UPDATED DOC_BACKUP=CREATED'
