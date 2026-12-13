$ErrorActionPreference = 'Stop'
$w = (Get-Location).Path + '\work'
$src = Join-Path $w 'sf25_audiofix_v8_5_project'
$dst = Join-Path $w 'sf25_audiofix_v8_6_project'
$srcDec = Join-Path $w 'v8_5_bank_decompiled'
$dec = Join-Path $w 'v8_6_bank_decompiled'
$pkg = Join-Path $w 'SF25_Experience_audiofix_v8_6_preview.kspkg'
$bankOnlyPkg = Join-Path $w 'v8_6_bank_only.kspkg'
$archive = 'D:\SF-25 Experience\versions\V8.6'
$root = 'D:\SF-25 Experience'
$docs = Join-Path $root 'docs'
$versionLog = Join-Path $docs 'VERSION_LOG.md'
$inventory = Join-Path $docs 'PACKAGE_INVENTORY.csv'
$backup = Join-Path $w 'archive_docs_backup_v8_6'
$gear = '{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
function Need([bool]$ok,[string]$msg){if(-not $ok){throw $msg}}
function Sha256([string]$path){(Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant()}
Write-Output 'V8.6 ARCHIVE PREFLIGHT'
Need (Test-Path -LiteralPath $pkg) 'V8.6 preview package missing.'
Need (Test-Path -LiteralPath $bankOnlyPkg) 'Bank-only verification package missing.'
Need (Test-Path -LiteralPath $dst) 'V8.6 project tree missing.'
Need (Test-Path -LiteralPath $versionLog) 'VERSION_LOG.md missing.'
Need (Test-Path -LiteralPath $inventory) 'PACKAGE_INVENTORY.csv missing.'
Need (-not (Test-Path -LiteralPath $archive)) 'V8.6 archive already exists; refusing overwrite.'
Need (-not (Test-Path -LiteralPath $backup)) 'Documentation backup directory already exists.'
Need (-not (Select-String -LiteralPath $versionLog -Pattern '^## V8\.6$' -Quiet)) 'V8.6 VERSION_LOG entry already exists.'
$rowsBefore = Import-Csv -LiteralPath $inventory
Need (@($rowsBefore | Where-Object Version -eq 'V8.6').Count -eq 0) 'V8.6 inventory row already exists.'
$packageHash = Sha256 $pkg
$packageBytes = (Get-Item -LiteralPath $pkg).Length
Need ($packageHash -eq '1E737E39B7F65CB96C405CB47503D35D81CCB443ACD897D98045B19DA5CD20D2') 'Preview package hash differs from verified build.'
Need ($packageBytes -eq 619661611) 'Preview package size differs from verified build.'
$basePkg = Join-Path $w 'SF25_Experience_audiofix_v8_5_preview.kspkg'
Need ((Sha256 $basePkg) -eq '0BA2501E6D1C72BB764915E7E4DBA4CD4A17105DC12AF8FCA918851712A8A053') 'V8.5 base package changed.'
Need ((Get-Item $pkg).LastWriteTimeUtc -gt [datetime]::MinValue) 'Preview timestamp unavailable.'

$payload = Join-Path $dst '_package_payload'
$payloadBank = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
$payloadStrings = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
$gearRel = 'metadata\Event\' + $gear
$gearMetaRel = 'metadata\Event\' + $gear
$srcGear = Join-Path $src $gearRel
$dstGear = Join-Path $dst $gearRel
$decGear = Join-Path $dec $gearMetaRel
$baseDecGear = Join-Path $srcDec $gearMetaRel
$items = @(
    [pscustomobject]@{Source=$pkg;Name=(Split-Path -Leaf $pkg)},
    [pscustomobject]@{Source=$bankOnlyPkg;Name='v8_6_bank_only.kspkg'},
    [pscustomobject]@{Source=(Join-Path $dst 'master_bank.fspro');Name='master_bank.fspro'},
    [pscustomobject]@{Source=$payloadBank;Name='master_bank.bank'},
    [pscustomobject]@{Source=$payloadStrings;Name='master_bank.strings.bank'},
    [pscustomobject]@{Source=(Join-Path $dst 'V8.6_manifest.json');Name='V8.6_manifest.json'},
    [pscustomobject]@{Source=(Join-Path $dst 'build_manifest.json');Name='build_manifest.json'},
    [pscustomobject]@{Source=(Join-Path $dst 'changes.json');Name='changes.json'},
    [pscustomobject]@{Source=(Join-Path $dst 'README.md');Name='README.md'},
    [pscustomobject]@{Source=(Join-Path $dst 'V8.6_verified_report_zh-TW.md');Name='V8.6_verified_report_zh-TW.md'},
    [pscustomobject]@{Source=(Join-Path $dst 'V8.6_gate_table_zh-TW.md');Name='V8.6_gate_table_zh-TW.md'},
    [pscustomobject]@{Source=(Join-Path $dst 'build_log.txt');Name='build_log.txt'},
    [pscustomobject]@{Source=(Join-Path $dst 'payload_file_hashes.csv');Name='payload_file_hashes.csv'},
    [pscustomobject]@{Source=(Join-Path $dst 'roundtrip_file_hashes.csv');Name='roundtrip_file_hashes.csv'},
    [pscustomobject]@{Source=(Join-Path $dst 'roundtrip_report.json');Name='roundtrip_report.json'},
    [pscustomobject]@{Source=(Join-Path $dst 'compiled_metadata_diff.csv');Name='compiled_metadata_diff.csv'},
    [pscustomobject]@{Source=(Join-Path $dst 'check-car_v8_5.txt');Name='check-car_v8_5.txt'},
    [pscustomobject]@{Source=(Join-Path $dst 'check-car_v8_6.txt');Name='check-car_v8_6.txt'},
    [pscustomobject]@{Source=(Join-Path $dst 'check-car_diff.txt');Name='check-car_diff.txt'},
    [pscustomobject]@{Source=(Join-Path $dst 'fmodbank_build.log');Name='fmodbank_build.log'},
    [pscustomobject]@{Source=(Join-Path $dst 'pack.log');Name='pack.log'},
    [pscustomobject]@{Source=(Join-Path $dst 'unpack.log');Name='unpack.log'},
    [pscustomobject]@{Source=(Join-Path $dst 'bank_only_pack.log');Name='bank_only_pack.log'},
    [pscustomobject]@{Source=(Join-Path $dst 'bank_decompile.log');Name='bank_decompile.log'},
    [pscustomobject]@{Source=$srcGear;Name='gearbox_event_source_v8_5.xml'},
    [pscustomobject]@{Source=$dstGear;Name='gearbox_event_source_v8_6.xml'},
    [pscustomobject]@{Source=$baseDecGear;Name='gearbox_event_decompiled_v8_5.xml'},
    [pscustomobject]@{Source=$decGear;Name='gearbox_event_decompiled_v8_6.xml'},
    [pscustomobject]@{Source=(Join-Path $w 'build_sf25_audiofix_v8_6.ps1');Name='build_sf25_audiofix_v8_6.ps1'},
    [pscustomobject]@{Source=(Join-Path $w 'continue_sf25_audiofix_v8_6.ps1');Name='continue_sf25_audiofix_v8_6.ps1'},
    [pscustomobject]@{Source=(Join-Path $w 'archive_sf25_audiofix_v8_6.ps1');Name='archive_sf25_audiofix_v8_6.ps1'}
)
foreach($item in $items){Need(Test-Path -LiteralPath $item.Source) "Archive source missing: $($item.Source)"}


$baseStrings = Join-Path (Join-Path (Join-Path $w 'sf25_audiofix_v8_5_project') '_package_payload') 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
Need ((Sha256 $payloadStrings) -eq (Sha256 $baseStrings)) 'master_bank.strings.bank changed from V8.5.'
Write-Output 'ARCHIVE INPUTS=PASS'
New-Item -ItemType Directory -Path $backup | Out-Null
Copy-Item -LiteralPath $versionLog -Destination (Join-Path $backup 'VERSION_LOG_before_V8.6.md')
Copy-Item -LiteralPath $inventory -Destination (Join-Path $backup 'PACKAGE_INVENTORY_before_V8.6.csv')
New-Item -ItemType Directory -Path $archive | Out-Null
foreach($item in $items){Copy-Item -LiteralPath $item.Source -Destination (Join-Path $archive $item.Name)}
$sourceTime = (Get-Item -LiteralPath $pkg).LastWriteTimeUtc
$archivePackage = Join-Path $archive (Split-Path -Leaf $pkg)
$archiveHash = Sha256 $archivePackage
$archiveBytes = (Get-Item -LiteralPath $archivePackage).Length
$archiveTime = (Get-Item -LiteralPath $archivePackage).LastWriteTimeUtc
Need ($archiveHash -eq $packageHash -and $archiveBytes -eq $packageBytes) 'V8.6 archived package hash or size mismatch.'
Need ($archiveTime -eq $sourceTime) 'V8.6 archived package timestamp mismatch.'
$archiveRows = foreach($file in Get-ChildItem -LiteralPath $archive -File | Sort-Object Name) {
    [pscustomobject]@{file=$file.Name;bytes=$file.Length;sha256=(Sha256 $file.FullName)}
}
[ordered]@{
    version='V8.6'
    base_version='V8.5'
    package=[ordered]@{
        file=(Split-Path -Leaf $pkg)
        bytes=$packageBytes
        sha256=$packageHash
        source_last_write_time_utc=$sourceTime.ToString('o')
        archive_last_write_time_utc=$archiveTime.ToString('o')
        timestamp_identical=$true
    }
    files=$archiveRows
    installed=$false
    runtime_auditioned=$false
} | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$sumLines = foreach($file in Get-ChildItem -LiteralPath $archive -File | Where-Object Name -ne 'SHA256SUMS.txt' | Sort-Object Name) {
    (Sha256 $file.FullName) + '  ' + $file.Name
}
$sumLines | Set-Content -LiteralPath (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII
$sumFailures = @()
foreach($line in Get-Content -LiteralPath (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII) {
    Need ($line -match '^([A-Fa-f0-9]{64})  (.+)$') 'Malformed V8.6 SHA256SUMS entry.'
    $path = Join-Path $archive $Matches[2]
    if (-not (Test-Path -LiteralPath $path)) { $sumFailures += $Matches[2]; continue }
    if ((Sha256 $path) -ne $Matches[1].ToUpperInvariant()) { $sumFailures += $Matches[2] }
}
Need ($sumFailures.Count -eq 0) "V8.6 SHA256SUMS verification failed: $($sumFailures -join ',')"
foreach($item in $items) {
    $target = Join-Path $archive $item.Name
    Need ((Sha256 $item.Source) -eq (Sha256 $target)) "Archived file differs from source: $($item.Name)"
}
Need ((Get-Item -LiteralPath $pkg).LastWriteTimeUtc -eq (Get-Item -LiteralPath $archivePackage).LastWriteTimeUtc) 'V8.6 source/archive package timestamp changed.'
Write-Output 'V8.6 ARCHIVE COPY AND CHECKSUMS PASS'
Write-Output "ARCHIVE=$archive"
Write-Output "ARCHIVED_ITEMS=$($items.Count)"
Write-Output "SHA256SUMS_ENTRIES=$($sumLines.Count) FAILURES=0"
Write-Output "PACKAGE_BYTES=$packageBytes"
Write-Output "PACKAGE_SHA256=$packageHash"
Write-Output "PACKAGE_TIMESTAMP_MATCH=TRUE"

