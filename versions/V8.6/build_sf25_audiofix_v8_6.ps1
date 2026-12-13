$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if (Get-Variable PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) { $PSNativeCommandUseErrorActionPreference = $false }
$w = (Get-Location).Path + '\work'
$src = Join-Path $w 'sf25_audiofix_v8_5_project'
$srcPkg = Join-Path $w 'SF25_Experience_audiofix_v8_5_preview.kspkg'
$srcRound = Join-Path $w 'sf25_audiofix_v8_5_roundtrip'
$srcDec = Join-Path $w 'v8_5_bank_decompiled'
$srcArchive = 'D:\SF-25 Experience\versions\V8.5'
$dst = Join-Path $w 'sf25_audiofix_v8_6_project'
$pkg = Join-Path $w 'SF25_Experience_audiofix_v8_6_preview.kspkg'
$fmod = Join-Path $w 'sf25_audiofix_v8_6_fmodbank'
$round = Join-Path $w 'sf25_audiofix_v8_6_roundtrip'
$stage = Join-Path $w 'v8_6_bank_stage'
$bankPkg = Join-Path $w 'v8_6_bank_only.kspkg'
$dec = Join-Path $w 'v8_6_bank_decompiled'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$gearRel = 'metadata\Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$gearMeta = 'Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$gearId = '{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}'
$groupId = '{c1e797a9-e2c5-4b48-b550-9f1fc1563890}'
function Need([bool]$ok, [string]$message) { if (-not $ok) { throw $message } }
function Hash256([string]$path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant() }
function FileMap([string]$root) {
    Need (Test-Path -LiteralPath $root) "Missing map root: $root"
    $map = @{}
    foreach ($file in Get-ChildItem -LiteralPath $root -File -Recurse) {
        $relative = $file.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\')
        $map[$relative] = Hash256 $file.FullName
    }
    return $map
}
function FileDiff($before, $after) {
    $keys = @($before.Keys + $after.Keys | Sort-Object -Unique)
    $result = @()
    foreach ($key in $keys) {
        if (-not $before.ContainsKey($key)) {
            $result += [pscustomobject]@{ file=$key; status='ADDED'; before=''; after=$after[$key] }
        } elseif (-not $after.ContainsKey($key)) {
            $result += [pscustomobject]@{ file=$key; status='REMOVED'; before=$before[$key]; after='' }
        } elseif ($before[$key] -ne $after[$key]) {
            $result += [pscustomobject]@{ file=$key; status='CHANGED'; before=$before[$key]; after=$after[$key] }
        }
    }
    return $result
}
function AssertMapEqual($before, $after, [string]$label) {
    $diff = @(FileDiff $before $after)
    Need ($diff.Count -eq 0) "$label differs: $($diff.Count) file differences."
}
function ReadXml([string]$path) {
    $doc = New-Object System.Xml.XmlDocument
    $doc.PreserveWhitespace = $true
    $doc.Load((Resolve-Path -LiteralPath $path).Path)
    return $doc
}
function WriteXml($doc, [string]$path) {
    $settings = New-Object System.Xml.XmlWriterSettings
    $settings.Encoding = New-Object System.Text.UTF8Encoding($false)
    $settings.Indent = $false
    $settings.NewLineHandling = [System.Xml.NewLineHandling]::None
    $writer = [System.Xml.XmlWriter]::Create($path, $settings)
    try { $doc.Save($writer) } finally { $writer.Dispose() }
}
function AssertGearVolume([string]$path, [string]$expected) {
    $doc = ReadXml $path
    $event = $doc.SelectSingleNode('/objects/object[@class="Event"]')
    Need ($null -ne $event -and $event.GetAttribute('id') -eq $gearId) 'Gearbox Event GUID mismatch.'
    $name = $event.SelectSingleNode('property[@name="name"]/value')
    Need ($null -ne $name -and $name.InnerText -ceq 'gearbox') 'Gearbox Event name mismatch.'
    $groups = @($doc.SelectNodes('/objects/object[@class="EventMixerGroup"]'))
    Need ($groups.Count -eq 1 -and $groups[0].GetAttribute('id') -eq $groupId) 'Gearbox EventMixerGroup mismatch.'
    $volume = $groups[0].SelectSingleNode('property[@name="volume"]/value')
    Need ($null -ne $volume -and $volume.InnerText -ceq $expected) "Gearbox volume mismatch; expected $expected."
    return $doc
}
function AssertOnlyGroupVolumeChanged([string]$beforePath, [string]$afterPath) {
    $before = ReadXml $beforePath
    $after = ReadXml $afterPath
    $oldObjects = @($before.SelectNodes('/objects/object'))
    $newObjects = @($after.SelectNodes('/objects/object'))
    Need ($oldObjects.Count -eq $newObjects.Count) 'Gearbox event object count changed.'
    $map = @{}
    foreach ($obj in $oldObjects) { $map[$obj.GetAttribute('id')] = $obj }
    foreach ($obj in $newObjects) {
        $id = $obj.GetAttribute('id')
        Need ($map.ContainsKey($id)) "Unexpected or added event object: $id"
        $old = $map[$id]
        Need ($old.GetAttribute('class') -ceq $obj.GetAttribute('class')) "Object class changed: $id"
        if ($id -eq $groupId) {
            $oldVolume = $old.SelectSingleNode('property[@name="volume"]/value')
            $newVolume = $obj.SelectSingleNode('property[@name="volume"]/value')
            Need ($null -ne $oldVolume -and $null -ne $newVolume) 'Gearbox volume property missing.'
            $oldVolume.InnerText = '__MASKED_VOLUME__'
            $newVolume.InnerText = '__MASKED_VOLUME__'
        }
        Need ($old.OuterXml -ceq $obj.OuterXml) "Unexpected gearbox event object edit: $id"
        [void]$map.Remove($id)
    }
    Need ($map.Count -eq 0) 'Gearbox event object removed.'
}
function Diagnostics([string]$path) {
    return ,@(Get-Content -LiteralPath $path | Where-Object { $_ -match '^\s*(ERROR|warn)\b' } | ForEach-Object { $_.Trim() } | Sort-Object)
}
Write-Output 'V8.6 PREFLIGHT'
foreach ($path in @($src,$srcPkg,$srcRound,$srcDec,(Join-Path $src 'V8.5_manifest.json'),(Join-Path $srcArchive 'SHA256SUMS.txt'),$ace)) {
    Need (Test-Path -LiteralPath $path) "Required input missing: $path"
}
foreach ($path in @($dst,$pkg,$fmod,$round,$stage,$bankPkg,$dec)) {
    Need (-not (Test-Path -LiteralPath $path)) "Output exists; refusing overwrite: $path"
}
$sourceManifest = Get-Content -LiteralPath (Join-Path $src 'V8.5_manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Need ($sourceManifest.version -eq 'V8.5' -and $sourceManifest.base_version -eq 'V8.4' -and $sourceManifest.installed -eq $false) 'V8.5 source manifest identity or install state invalid.'
$sourceHash = Hash256 $srcPkg
$sourceBytes = (Get-Item -LiteralPath $srcPkg).Length
Need ($sourceManifest.package.sha256 -eq $sourceHash -and [long]$sourceManifest.package.bytes -eq $sourceBytes) 'V8.5 package does not match manifest.'
$archivedV85 = Join-Path $srcArchive (Split-Path -Leaf $srcPkg)
Need ((Hash256 $archivedV85) -eq $sourceHash) 'V8.5 archive package hash mismatch.'
Need ((Get-Item $srcPkg).LastWriteTimeUtc -eq (Get-Item $archivedV85).LastWriteTimeUtc) 'V8.5 archive timestamp mismatch.'
foreach ($line in Get-Content -LiteralPath (Join-Path $srcArchive 'SHA256SUMS.txt') -Encoding ASCII) {
    Need ($line -match '^([A-Fa-f0-9]{64})  (.+)$') 'Malformed V8.5 archive checksum line.'
    $archiveFile = Join-Path $srcArchive $Matches[2]
    Need (Test-Path -LiteralPath $archiveFile) "V8.5 archived file missing: $($Matches[2])"
    Need ((Hash256 $archiveFile) -eq $Matches[1].ToUpperInvariant()) "V8.5 archive checksum mismatch: $($Matches[2])"
}
$sourcePayload = Join-Path $src '_package_payload'
$sourceAssets = Join-Path $src 'assets'
$sourceMetadata = Join-Path $src 'metadata'
$basePayloadMap = FileMap $sourcePayload
$baseRoundMap = FileMap $srcRound
$baseAssetMap = FileMap $sourceAssets
$baseMetadataMap = FileMap $sourceMetadata
Need ($basePayloadMap.Count -eq 516 -and $baseRoundMap.Count -eq 516) 'V8.5 payload / roundtrip count mismatch.'
AssertMapEqual $basePayloadMap $baseRoundMap 'V8.5 payload roundtrip'
Need ($baseAssetMap.Count -eq 688) "Unexpected V8.5 source asset count: $($baseAssetMap.Count)."
$stringsRelative = 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
$stringsHash = $basePayloadMap[$stringsRelative]
Need ($null -ne $stringsHash) 'V8.5 strings bank missing.'
Write-Output 'VALIDATE GEARBOX BASELINE'
$sourceGear = Join-Path $src $gearRel
$sourceGearDoc = AssertGearVolume $sourceGear '-6'
$sourceMixerVolume = $sourceGearDoc.SelectSingleNode('/objects/object[@class="MixerInput"]/property[@name="volume"]/value')
Need ($null -ne $sourceMixerVolume -and $sourceMixerVolume.InnerText -ceq '3.9987679') 'Unexpected V8.5 Gearbox MixerInput volume.'
Write-Output 'CLONE AND CHANGE GEARBOX VOLUME ONLY'
New-Item -ItemType Directory -Path $dst | Out-Null
foreach ($folder in @('assets','metadata','_bank','_package_payload')) {
    Copy-Item -LiteralPath (Join-Path $src $folder) -Destination $dst -Recurse
}
Copy-Item -LiteralPath (Join-Path $src 'master_bank.fspro') -Destination $dst
$gearPath = Join-Path $dst $gearRel
$gearDoc = ReadXml $gearPath
$gearGroup = $gearDoc.SelectSingleNode('/objects/object[@class="EventMixerGroup" and @id="{c1e797a9-e2c5-4b48-b550-9f1fc1563890}"]')
Need ($null -ne $gearGroup) 'Copied Gearbox mixer group missing.'
$gearVolume = $gearGroup.SelectSingleNode('property[@name="volume"]/value')
Need ($gearVolume.InnerText -ceq '-6') 'Copied V8.5 Gearbox volume mismatch.'
$gearVolume.InnerText = '-80'
WriteXml $gearDoc $gearPath
AssertGearVolume $gearPath '-80' | Out-Null
AssertOnlyGroupVolumeChanged $sourceGear $gearPath
$editAssetMap = FileMap (Join-Path $dst 'assets')
$editMetadataMap = FileMap (Join-Path $dst 'metadata')
AssertMapEqual $baseAssetMap $editAssetMap 'V8.5 / V8.6 source assets'
$sourceMetadataDiff = @(FileDiff $baseMetadataMap $editMetadataMap)
$changedSourceMetadata = @($sourceMetadataDiff | Where-Object status -eq 'CHANGED')
$nonChangedSourceMetadata = @($sourceMetadataDiff | Where-Object status -ne 'CHANGED')
Need ($changedSourceMetadata.Count -eq 1 -and $changedSourceMetadata[0].file -eq $gearMeta -and $nonChangedSourceMetadata.Count -eq 0) 'Source metadata changed outside the Gearbox Event XML.'
AssertMapEqual $basePayloadMap (FileMap (Join-Path $dst '_package_payload')) 'Payload before FMOD compile'
Write-Output 'SOURCE_EDIT=PASS METADATA_FILES_CHANGED=1 GEARBOX_ONLY=TRUE ASSETS_IDENTICAL=TRUE'
Write-Output 'COMPILE FMOD BANK'
$bankEnvHad = Test-Path Env:ACECONV_BANK_VORBIS
$bankEnvOld = $env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS = '0.8'
try {
    New-Item -ItemType Directory -Path $fmod | Out-Null
    & $ace fmodbank $dst $fmod *> (Join-Path $dst 'fmodbank_build.log')
    $fmodExit = $LASTEXITCODE
} finally {
    if ($bankEnvHad) { $env:ACECONV_BANK_VORBIS = $bankEnvOld }
    else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
Need ($fmodExit -eq 0) "aceconv fmodbank exit code $fmodExit."
$builtBank = Get-ChildItem -LiteralPath $fmod -File -Recurse | Where-Object Name -eq 'master_bank_template.bank' | Select-Object -First 1
Need ($null -ne $builtBank -and $builtBank.Length -gt 0) 'Compiled master_bank_template.bank missing.'
$payload = Join-Path $dst '_package_payload'
$payloadBank = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
$payloadStrings = Join-Path $payload $stringsRelative
Copy-Item -LiteralPath $builtBank.FullName -Destination (Join-Path $dst '_bank\master_bank_template.bank') -Force
Copy-Item -LiteralPath $builtBank.FullName -Destination $payloadBank -Force
Need ((Hash256 $payloadStrings) -eq $stringsHash) 'V8.6 strings bank changed.'
$payloadMap = FileMap $payload
$payloadDiff = @(FileDiff $basePayloadMap $payloadMap)
$changedPayload = @($payloadDiff | Where-Object status -eq 'CHANGED')
$otherPayloadDiff = @($payloadDiff | Where-Object status -ne 'CHANGED')
Need ($payloadMap.Count -eq 516 -and $changedPayload.Count -eq 1 -and $changedPayload[0].file -eq 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank' -and $otherPayloadDiff.Count -eq 0) 'Package payload changed outside master_bank.bank.'
Get-ChildItem -LiteralPath $payload -File -Recurse | ForEach-Object {
    $relative = $_.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\')
    [pscustomobject]@{file=$relative;bytes=$_.Length;sha256=(Hash256 $_.FullName)}
} | Export-Csv (Join-Path $dst 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8
$bankHash = Hash256 $payloadBank
Write-Output 'PACK V8.6 PREVIEW'
$packEnvHad = Test-Path Env:ACECONV_BANK_VORBIS
$packEnvOld = $env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS = '0.8'
try {
    & $ace pack $payload $pkg *> (Join-Path $dst 'pack.log')
    $packExit = $LASTEXITCODE
} finally {
    if ($packEnvHad) { $env:ACECONV_BANK_VORBIS = $packEnvOld }
    else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
Need ($packExit -eq 0 -and (Test-Path -LiteralPath $pkg)) "aceconv pack exit code $packExit."
$packageHash = Hash256 $pkg
$packageBytes = (Get-Item $pkg).Length
Write-Output 'CHECK-CAR V8.5 VS V8.6'
& $ace check-car $srcPkg *> (Join-Path $dst 'check-car_v8_5.txt')
$check85 = $LASTEXITCODE
& $ace check-car $pkg *> (Join-Path $dst 'check-car_v8_6.txt')
$check86 = $LASTEXITCODE
$diag85 = Diagnostics (Join-Path $dst 'check-car_v8_5.txt')
$diag86 = Diagnostics (Join-Path $dst 'check-car_v8_6.txt')
$diagDiff = @(Compare-Object $diag85 $diag86 -CaseSensitive)
if ($diagDiff.Count -eq 0) { 'No diagnostic differences from V8.5.' | Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8 }
else { $diagDiff | Format-Table | Out-String | Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8 }
Need ($check85 -eq $check86 -and $diagDiff.Count -eq 0) 'check-car diagnostics differ from V8.5.'
$errors = @($diag86 | Where-Object { $_ -match '^ERROR\b' }).Count
$warnings = @($diag86 | Where-Object { $_ -match '^warn\b' }).Count
Write-Output 'FULL PACKAGE ROUNDTRIP'
& $ace unpack $pkg $round *> (Join-Path $dst 'unpack.log')
$unpackExit = $LASTEXITCODE
Need ($unpackExit -eq 0 -and (Test-Path -LiteralPath $round)) "aceconv unpack exit code $unpackExit."
$roundMap = FileMap $round
$roundDiff = @(FileDiff $payloadMap $roundMap)
Need ($roundMap.Count -eq 516 -and $roundDiff.Count -eq 0) 'V8.6 package roundtrip hash mismatch.'
$roundRows = foreach ($key in ($roundMap.Keys | Sort-Object)) {
    [pscustomobject]@{file=$key;payload_sha256=$payloadMap[$key];roundtrip_sha256=$roundMap[$key];match=($payloadMap[$key] -eq $roundMap[$key])}
}
$roundRows | Export-Csv (Join-Path $dst 'roundtrip_file_hashes.csv') -NoTypeInformation -Encoding UTF8
[ordered]@{result='PASS';base_version='V8.5';files=$roundMap.Count;added=0;removed=0;sha256_mismatches=0;aceconv_bank_vorbis='0.8'} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $dst 'roundtrip_report.json') -Encoding UTF8
Write-Output 'INDEPENDENT BANK-ONLY DECOMPILE'
New-Item -ItemType Directory -Path (Join-Path $stage 'content\sfx') -Force | Out-Null
Copy-Item -LiteralPath $payloadBank -Destination (Join-Path $stage 'content\sfx\master_bank.bank')
Copy-Item -LiteralPath $payloadStrings -Destination (Join-Path $stage 'content\sfx\master_bank.strings.bank')
& $ace pack $stage $bankPkg *> (Join-Path $dst 'bank_only_pack.log')
$bankPackExit = $LASTEXITCODE
Need ($bankPackExit -eq 0 -and (Test-Path -LiteralPath $bankPkg)) 'Independent bank-only pack failed.'
& $ace fmod-decompile $bankPkg 'master_bank' $dec *> (Join-Path $dst 'bank_decompile.log')
$decompileExit = $LASTEXITCODE
Need ($decompileExit -eq 0 -and (Test-Path -LiteralPath $dec)) 'Independent FMOD decompile failed.'
$compiledGear = Join-Path $dec ('metadata\' + $gearMeta)
$baseCompiledGear = Join-Path $srcDec ('metadata\' + $gearMeta)
AssertGearVolume $compiledGear '-80' | Out-Null
AssertOnlyGroupVolumeChanged $baseCompiledGear $compiledGear
$oldCompiledMap = FileMap (Join-Path $srcDec 'metadata')
$newCompiledMap = FileMap (Join-Path $dec 'metadata')
$compiledDiff = @(FileDiff $oldCompiledMap $newCompiledMap)
$changedCompiled = @($compiledDiff | Where-Object status -eq 'CHANGED')
$otherCompiledDiff = @($compiledDiff | Where-Object status -ne 'CHANGED')
Need ($changedCompiled.Count -eq 1 -and $changedCompiled[0].file -eq $gearMeta -and $otherCompiledDiff.Count -eq 0) 'Compiled metadata changed outside Gearbox Event XML.'
$compiledDiff | Export-Csv (Join-Path $dst 'compiled_metadata_diff.csv') -NoTypeInformation -Encoding UTF8
$oldPcm = FileMap (Join-Path $srcDec 'assets\master_bank')
$newPcm = FileMap (Join-Path $dec 'assets\master_bank')
$pcmDiff = @(FileDiff $oldPcm $newPcm)
Need ($oldPcm.Count -eq 687 -and $newPcm.Count -eq 687 -and $pcmDiff.Count -eq 0) 'Decoded PCM hash mismatch.'
Need ((Hash256 $srcPkg) -eq $sourceHash) 'V8.5 package changed during V8.6 build.'
AssertMapEqual $basePayloadMap (FileMap $sourcePayload) 'V8.5 original payload after build'
AssertMapEqual $baseAssetMap (FileMap $sourceAssets) 'V8.5 original assets after build'
AssertMapEqual $baseMetadataMap (FileMap $sourceMetadata) 'V8.5 original metadata after build'
Write-Output 'V8.6 BUILD VALIDATION PASS'
Write-Output "SOURCE_PACKAGE_SHA256=$sourceHash"
Write-Output "PREVIEW=$pkg"
Write-Output "PACKAGE_BYTES=$packageBytes"
Write-Output "PACKAGE_SHA256=$packageHash"
Write-Output "BANK_SHA256=$bankHash"
Write-Output "SOURCE_METADATA_CHANGED=$($changedSourceMetadata.Count)"
Write-Output "COMPILED_METADATA_CHANGED=$($changedCompiled.Count)"
Write-Output "PCM_FILES=$($oldPcm.Count) HASH_MISMATCH=0"
Write-Output "ROUNDTRIP=$($roundMap.Count)/516 ADDED=0 REMOVED=0 HASH_MISMATCH=0"
Write-Output "CHECK_CAR=$check85/$check86 ERRORS=$errors WARNINGS=$warnings DIFF=$($diagDiff.Count)"
Write-Output "BANK_ONLY_PACK=$bankPackExit DECOMPILE=$decompileExit"
Write-Output 'INSTALLED=FALSE RUNTIME_AUDITIONED=FALSE'
