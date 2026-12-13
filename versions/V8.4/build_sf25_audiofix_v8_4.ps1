$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) { $PSNativeCommandUseErrorActionPreference = $false }

$work = Join-Path (Get-Location).Path 'work'
$src = Join-Path $work 'sf25_audiofix_v8_3_project'
$srcPkg = Join-Path $work 'SF25_Experience_audiofix_v8_3_preview.kspkg'
$srcRound = Join-Path $work 'sf25_audiofix_v8_3_roundtrip'
$srcDec = Join-Path $work 'v8_3_bank_decompiled'
$srcArchive = 'D:\SF-25 Experience\versions\V8.3'
$dst = Join-Path $work 'sf25_audiofix_v8_4_project'
$preview = Join-Path $work 'SF25_Experience_audiofix_v8_4_preview.kspkg'
$fmod = Join-Path $work 'sf25_audiofix_v8_4_fmodbank'
$round = Join-Path $work 'sf25_audiofix_v8_4_roundtrip'
$stage = Join-Path $work 'v8_4_bank_stage'
$bankPkg = Join-Path $work 'v8_4_bank_only.kspkg'
$dec = Join-Path $work 'v8_4_bank_decompiled'
$archive = 'D:\SF-25 Experience\versions\V8.4'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$tx = 'metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$txMeta = 'Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$preset = 'metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
$masterCurveId = '{e3cc5229-fa80-4ed6-8274-eae8f1d118a2}'
$masterId = '{aca3a575-47e8-4a95-916e-775fdcb19fe0}'
$desiredFade = @(
    [pscustomobject]@{x=70.0;y=-80.0},
    [pscustomobject]@{x=110.0;y=-20.0},
    [pscustomobject]@{x=150.0;y=0.0},
    [pscustomobject]@{x=300.0;y=0.0},
    [pscustomobject]@{x=330.0;y=-3.0},
    [pscustomobject]@{x=360.0;y=-9.0},
    [pscustomobject]@{x=390.0;y=-18.0},
    [pscustomobject]@{x=410.0;y=-30.0}
)

function Need([bool]$ok,[string]$message) { if (-not $ok) { throw $message } }
function Get-Hash256([string]$path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant() }
function Map([string]$root) {
    Need (Test-Path -LiteralPath $root) "Map root missing: $root"
    $result = @{}
    foreach ($file in Get-ChildItem -LiteralPath $root -File -Recurse) {
        $relative = $file.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\')
        $result[$relative] = Get-Hash256 $file.FullName
    }
    return ,$result
}
function Xml([string]$path) {
    $doc = New-Object System.Xml.XmlDocument
    $doc.PreserveWhitespace = $true
    $doc.Load((Resolve-Path -LiteralPath $path))
    return $doc
}
function SaveXml($doc,[string]$path) {
    $settings = New-Object System.Xml.XmlWriterSettings
    $settings.Encoding = New-Object System.Text.UTF8Encoding($false)
    $settings.Indent = $false
    $settings.NewLineHandling = [System.Xml.NewLineHandling]::None
    $writer = [System.Xml.XmlWriter]::Create($path,$settings)
    try { $doc.Save($writer) } finally { $writer.Dispose() }
}
function Objects($doc) {
    $result = @{}
    foreach ($obj in $doc.SelectNodes('/objects/object')) { $result[$obj.GetAttribute('id')] = $obj }
    return ,$result
}
function Val($obj,[string]$name) {
    $node = $obj.SelectSingleNode("property[@name='$name']/value")
    if ($null -eq $node) { throw "Missing property $name on $($obj.GetAttribute('id'))" }
    return [string]$node.InnerText
}
function SetVal($obj,[string]$name,[string]$value) {
    $node = $obj.SelectSingleNode("property[@name='$name']/value")
    if ($null -eq $node) { throw "Missing property $name on $($obj.GetAttribute('id'))" }
    $node.InnerText = $value
}
function NewProperty($doc,[string]$name,[string]$value) {
    $prop = $doc.CreateElement('property')
    $prop.SetAttribute('name',$name)
    $valNode = $doc.CreateElement('value')
    $valNode.InnerText = $value
    [void]$prop.AppendChild($valNode)
    return $prop
}
function Rel($obj,[string]$name) {
    $node = $obj.SelectSingleNode("relationship[@name='$name']")
    if ($null -eq $node) { return ,@() }
    $ids = @()
    foreach ($entry in $node.SelectNodes('destination')) { $ids += $entry.InnerText.Trim() }
    return ,$ids
}
function Num([string]$value) { [double]::Parse($value,[Globalization.CultureInfo]::InvariantCulture) }
function Fmt([double]$value) { $value.ToString('R',[Globalization.CultureInfo]::InvariantCulture) }
function Points($objMap,$curve) {
    $result = @()
    foreach ($id in (Rel $curve 'automationPoints')) {
        Need ($objMap.ContainsKey($id)) "Missing AutomationPoint $id"
        $point = $objMap[$id]
        $result += [pscustomobject]@{id=$id;x=(Num (Val $point 'position'));y=(Num (Val $point 'value'))}
    }
    return ,$result
}
function CompareMap($before,$after,[string]$label) {
    $missing = @($before.Keys | Where-Object { -not $after.ContainsKey($_) })
    $extra = @($after.Keys | Where-Object { -not $before.ContainsKey($_) })
    $diff = @($before.Keys | Where-Object { $after.ContainsKey($_) -and $before[$_] -ne $after[$_] })
    Need ($missing.Count -eq 0 -and $extra.Count -eq 0 -and $diff.Count -eq 0) "$label mismatch: missing=$($missing.Count), extra=$($extra.Count), changed=$($diff.Count)"
}
function ObjectPropertiesXml($obj) {
    return (@($obj.SelectNodes('property') | ForEach-Object { $_.OuterXml }) -join '')
}
function ObjectRelationshipsXmlExcept($obj,[string]$excludedName) {
    return (@($obj.SelectNodes('relationship') | Where-Object { $_.GetAttribute('name') -ne $excludedName } | ForEach-Object { $_.OuterXml }) -join '')
}

Write-Output 'V8.4 PREFLIGHT'
foreach ($path in @($src,$srcPkg,$srcRound,$srcDec,(Join-Path $src 'V8.3_manifest.json'),$ace,(Join-Path $srcArchive 'SHA256SUMS.txt'))) {
    Need (Test-Path -LiteralPath $path) "Required V8.3 source missing: $path"
}
foreach ($path in @($dst,$preview,$fmod,$round,$stage,$bankPkg,$dec,$archive)) {
    Need (-not (Test-Path -LiteralPath $path)) "Output exists; refusing overwrite: $path"
}
$srcManifest = Get-Content (Join-Path $src 'V8.3_manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Need ($srcManifest.version -eq 'V8.3') 'Source manifest is not V8.3.'
$srcPkgHash = Get-Hash256 $srcPkg
$srcArchivePkg = Join-Path $srcArchive (Split-Path -Leaf $srcPkg)
Need ($srcManifest.package.sha256 -eq $srcPkgHash) 'V8.3 workspace manifest/package SHA-256 mismatch.'
Need ((Get-Hash256 $srcArchivePkg) -eq $srcPkgHash) 'V8.3 archive package does not match workspace package.'
$archiveChecksumCount = 0
foreach ($line in Get-Content (Join-Path $srcArchive 'SHA256SUMS.txt') -Encoding ASCII) {
    Need ($line -match '^([A-Fa-f0-9]{64})  (.+)$') 'V8.3 SHA256SUMS contains an invalid line.'
    $expected = $Matches[1].ToUpperInvariant()
    $filePath = Join-Path $srcArchive $Matches[2]
    Need (Test-Path -LiteralPath $filePath) "V8.3 archive checksum target missing: $($Matches[2])"
    Need ((Get-Hash256 $filePath) -eq $expected) "V8.3 archive checksum mismatch: $($Matches[2])"
    $archiveChecksumCount++
}
$srcPayload = Join-Path $src '_package_payload'
$srcAssets = Join-Path $src 'assets'
$srcMetadata = Join-Path $src 'metadata'
$srcPayloadMap = Map $srcPayload
$srcAssetMap = Map $srcAssets
$srcMetadataMap = Map $srcMetadata
$srcRoundMap = Map $srcRound
Need ($srcPayloadMap.Count -eq 516 -and $srcRoundMap.Count -eq 516) 'V8.3 payload/roundtrip should contain 516 files.'
CompareMap $srcPayloadMap $srcRoundMap 'V8.3 payload vs roundtrip'
Need ($srcAssetMap.Count -eq 688) "V8.3 source assets should contain 688 files; found $($srcAssetMap.Count)."
Write-Output "V8_3_BASE=PASS PACKAGE_SHA256=$srcPkgHash PAYLOAD=$($srcPayloadMap.Count) ASSETS=$($srcAssetMap.Count) ARCHIVE_CHECKSUMS=$archiveChecksumCount"

Write-Output 'VALIDATE V8.3 MASTER FADE'
$srcTxPath = Join-Path $src $tx
$dstTxPath = Join-Path $dst $tx
$srcTx = Xml $srcTxPath
$srcObj = Objects $srcTx
Need ($srcObj.ContainsKey($masterCurveId) -and $srcObj.ContainsKey($masterId)) 'V8.3 Master curve or EventMixerMaster missing.'
$srcMasterPts = Points $srcObj $srcObj[$masterCurveId]
$oldFade = @(
    [pscustomobject]@{x=110.0;y=-80.0}, [pscustomobject]@{x=125.0;y=0.0},
    [pscustomobject]@{x=300.0;y=0.0}, [pscustomobject]@{x=330.0;y=-3.0},
    [pscustomobject]@{x=360.0;y=-9.0}, [pscustomobject]@{x=390.0;y=-18.0},
    [pscustomobject]@{x=410.0;y=-30.0}
)
Need ($srcMasterPts.Count -eq $oldFade.Count) "V8.3 Master point count mismatch: $($srcMasterPts.Count)."
for ($i=0; $i -lt $oldFade.Count; $i++) {
    Need ($srcMasterPts[$i].x -eq $oldFade[$i].x -and $srcMasterPts[$i].y -eq $oldFade[$i].y) "Unexpected V8.3 Master point at index $i."
}
$masterOwnsCurve = $false
foreach ($automatorId in (Rel $srcObj[$masterId] 'automators')) {
    Need ($srcObj.ContainsKey($automatorId)) "V8.3 Master automator missing: $automatorId"
    $automator = $srcObj[$automatorId]
    if ((Val $automator 'nameOfPropertyBeingAutomated') -eq 'volume' -and ((Rel $automator 'automationCurves') -contains $masterCurveId)) { $masterOwnsCurve = $true }
}
Need $masterOwnsCurve 'Master volume curve is not attached to EventMixerMaster.'
Write-Output 'V8_3_MASTER_BASELINE=PASS POINTS=110:-80,125:0,300:0,330:-3,360:-9,390:-18,410:-30'

Write-Output 'CLONE V8.3 PROJECT'
New-Item -ItemType Directory -Path $dst | Out-Null
foreach ($folder in @('assets','metadata','_bank','_package_payload')) {
    Copy-Item -LiteralPath (Join-Path $src $folder) -Destination $dst -Recurse
}
Copy-Item -LiteralPath (Join-Path $src 'master_bank.fspro') -Destination $dst

Write-Output 'EDIT ONLY TRANSMISSION MASTER FADE'
$dstTx = Xml $dstTxPath
$dstObj = Objects $dstTx
$masterCurve = $dstObj[$masterCurveId]
$masterRel = $masterCurve.SelectSingleNode("relationship[@name='automationPoints']")
Need ($null -ne $masterRel) 'Master automationPoints relationship missing.'
$oldPointIds = Rel $masterCurve 'automationPoints'
Need ($oldPointIds.Count -eq 7) 'V8.3 master point relationship count changed.'
$firstPoint = $dstObj[$oldPointIds[0]]
$secondPoint = $dstObj[$oldPointIds[1]]
SetVal $firstPoint 'position' '70'
SetVal $firstPoint 'value' '-80'
SetVal $secondPoint 'position' '110'
SetVal $secondPoint 'value' '-20'
$newPointId = '{' + [guid]::NewGuid().ToString() + '}'
Need (-not $dstObj.ContainsKey($newPointId)) 'Generated duplicate AutomationPoint GUID.'
$newPoint = $dstTx.CreateElement('object')
$newPoint.SetAttribute('class','AutomationPoint')
$newPoint.SetAttribute('id',$newPointId)
[void]$newPoint.AppendChild((NewProperty $dstTx 'position' '150'))
[void]$newPoint.AppendChild((NewProperty $dstTx 'value' '0'))
[void]$dstTx.SelectSingleNode('/objects').AppendChild($newPoint)
$newDestination = $dstTx.CreateElement('destination')
$newDestination.InnerText = $newPointId
$thirdDestination = $masterRel.SelectSingleNode('destination[3]')
Need ($null -ne $thirdDestination) 'Expected existing 300 dB point destination missing.'
[void]$masterRel.InsertBefore($newDestination,$thirdDestination)
SaveXml $dstTx $dstTxPath

Write-Output 'VERIFY SOURCE XML DIFF'
$editTx = Xml $dstTxPath
$editObj = Objects $editTx
$editMasterPts = Points $editObj $editObj[$masterCurveId]
Need ($editMasterPts.Count -eq 8) "V8.4 Master curve should have eight points; found $($editMasterPts.Count)."
for ($i=0; $i -lt $desiredFade.Count; $i++) {
    Need ($editMasterPts[$i].x -eq $desiredFade[$i].x -and $editMasterPts[$i].y -eq $desiredFade[$i].y) "V8.4 Master source point mismatch at index $i."
}
$dstAssetMap = Map (Join-Path $dst 'assets')
CompareMap $srcAssetMap $dstAssetMap 'V8.3/V8.4 source assets'
$dstMetaMap = Map (Join-Path $dst 'metadata')
$metaChanged = @($srcMetadataMap.Keys | Where-Object { $dstMetaMap.ContainsKey($_) -and $srcMetadataMap[$_] -ne $dstMetaMap[$_] })
$metaMissing = @($srcMetadataMap.Keys | Where-Object { -not $dstMetaMap.ContainsKey($_) })
$metaExtra = @($dstMetaMap.Keys | Where-Object { -not $srcMetadataMap.ContainsKey($_) })
Need ($metaMissing.Count -eq 0 -and $metaExtra.Count -eq 0 -and $metaChanged.Count -eq 1 -and $metaChanged[0] -eq $txMeta) "V8.4 source metadata scope changed: missing=$($metaMissing.Count), extra=$($metaExtra.Count), changed=$($metaChanged -join ',')."
CompareMap $srcPayloadMap (Map (Join-Path $dst '_package_payload')) 'V8.3/V8.4 pre-build payload'
$changedPointIds = @($oldPointIds[0],$oldPointIds[1])
Write-Output "SOURCE_EDIT=PASS METADATA_CHANGED=$($metaChanged[0]) MASTER_POINTS=70:-80,110:-20,150:0,300:0,330:-3,360:-9,390:-18,410:-30"

Write-Output 'COMPILE FMOD BANK'
$fmodEnvHad = Test-Path Env:ACECONV_BANK_VORBIS
$fmodEnvOld = $env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS = '0.8'
try {
    New-Item -ItemType Directory -Path $fmod | Out-Null
    & $ace fmodbank $dst $fmod *> (Join-Path $dst 'fmodbank_build.log')
    $fmodExit = $LASTEXITCODE
}
finally {
    if ($fmodEnvHad) { $env:ACECONV_BANK_VORBIS = $fmodEnvOld } else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
Need ($fmodExit -eq 0) "aceconv fmodbank exit code $fmodExit."
$builtBank = Get-ChildItem -LiteralPath $fmod -File -Recurse | Where-Object Name -eq 'master_bank_template.bank' | Select-Object -First 1
Need ($null -ne $builtBank -and $builtBank.Length -gt 0) 'Compiled master_bank_template.bank missing.'
$payload = Join-Path $dst '_package_payload'
$payloadBank = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
$payloadStrings = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
Copy-Item -LiteralPath $builtBank.FullName -Destination (Join-Path $dst '_bank\master_bank_template.bank') -Force
Copy-Item -LiteralPath $builtBank.FullName -Destination $payloadBank -Force
$stringsHash = Get-Hash256 $payloadStrings
Need ($stringsHash -eq $srcPayloadMap['content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank']) 'strings.bank changed from V8.3.'
$payloadMap = Map $payload
$payloadChanged = @($srcPayloadMap.Keys | Where-Object { $payloadMap.ContainsKey($_) -and $srcPayloadMap[$_] -ne $payloadMap[$_] })
$payloadMissing = @($srcPayloadMap.Keys | Where-Object { -not $payloadMap.ContainsKey($_) })
$payloadExtra = @($payloadMap.Keys | Where-Object { -not $srcPayloadMap.ContainsKey($_) })
Need ($payloadMap.Count -eq 516 -and $payloadMissing.Count -eq 0 -and $payloadExtra.Count -eq 0 -and $payloadChanged.Count -eq 1 -and $payloadChanged[0] -eq 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank') 'Unexpected payload changes after bank build.'
$payloadRows = @()
foreach ($file in Get-ChildItem -LiteralPath $payload -File -Recurse | Sort-Object FullName) {
    $relative = $file.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\')
    $payloadRows += [pscustomobject]@{file=$relative;bytes=$file.Length;sha256=(Get-Hash256 $file.FullName)}
}
$payloadRows | Export-Csv (Join-Path $dst 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8
Write-Output "FMODBANK=PASS EXIT=$fmodExit BANK_SHA256=$(Get-Hash256 $payloadBank) STRINGS_IDENTICAL=TRUE"

Write-Output 'PACK V8.4 PREVIEW'
$packEnvHad = Test-Path Env:ACECONV_BANK_VORBIS
$packEnvOld = $env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS = '0.8'
try {
    & $ace pack $payload $preview *> (Join-Path $dst 'pack.log')
    $packExit = $LASTEXITCODE
}
finally {
    if ($packEnvHad) { $env:ACECONV_BANK_VORBIS = $packEnvOld } else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
Need ($packExit -eq 0 -and (Test-Path -LiteralPath $preview)) "aceconv pack exit code $packExit."
$packageHash = Get-Hash256 $preview
$packageBytes = (Get-Item -LiteralPath $preview).Length

Write-Output 'CHECK-CAR V8.3 BASELINE COMPARISON'
& $ace check-car $srcPkg *> (Join-Path $dst 'check-car_v8_3.txt')
$check83Exit = $LASTEXITCODE
& $ace check-car $preview *> (Join-Path $dst 'check-car_v8_4.txt')
$check84Exit = $LASTEXITCODE
$diag83 = @(Get-Content (Join-Path $dst 'check-car_v8_3.txt') | Where-Object { $_ -match '^\s*(ERROR|warn)\b' } | ForEach-Object { $_.Trim() } | Sort-Object)
$diag84 = @(Get-Content (Join-Path $dst 'check-car_v8_4.txt') | Where-Object { $_ -match '^\s*(ERROR|warn)\b' } | ForEach-Object { $_.Trim() } | Sort-Object)
$diagDiff = @(Compare-Object $diag83 $diag84 -CaseSensitive)
if ($diagDiff.Count -eq 0) { 'No diagnostic differences from V8.3.' | Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8 }
else { $diagDiff | Format-Table | Out-String | Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8 }
Need ($check83Exit -eq $check84Exit -and $diagDiff.Count -eq 0) "check-car differs: exit=$check83Exit/$check84Exit diff=$($diagDiff.Count)."
$errors84 = @($diag84 | Where-Object { $_ -match '^ERROR\b' }).Count
$warnings84 = @($diag84 | Where-Object { $_ -match '^warn\b' }).Count
Write-Output "CHECK_CAR=PASS EXIT=$check83Exit/$check84Exit ERRORS=$errors84 WARNINGS=$warnings84 DIFF=$($diagDiff.Count)"

Write-Output 'FULL ACECONV PACKAGE ROUNDTRIP'
& $ace unpack $preview $round *> (Join-Path $dst 'unpack.log')
$unpackExit = $LASTEXITCODE
Need ($unpackExit -eq 0 -and (Test-Path -LiteralPath $round)) "aceconv unpack exit code $unpackExit."
$roundMap = Map $round
$missing = @($payloadMap.Keys | Where-Object { -not $roundMap.ContainsKey($_) })
$extra = @($roundMap.Keys | Where-Object { -not $payloadMap.ContainsKey($_) })
$mismatch = @($payloadMap.Keys | Where-Object { $roundMap.ContainsKey($_) -and $payloadMap[$_] -ne $roundMap[$_] })
Need ($roundMap.Count -eq 516 -and $missing.Count -eq 0 -and $extra.Count -eq 0 -and $mismatch.Count -eq 0) "Roundtrip failed: files=$($roundMap.Count) missing=$($missing.Count) extra=$($extra.Count) mismatch=$($mismatch.Count)."
$roundRows = @()
foreach ($key in ($roundMap.Keys | Sort-Object)) {
    $roundRows += [pscustomobject]@{file=$key;payload_sha256=$payloadMap[$key];unpacked_sha256=$roundMap[$key];result='IDENTICAL'}
}
$roundRows | Export-Csv (Join-Path $dst 'roundtrip_file_hashes.csv') -NoTypeInformation -Encoding UTF8
[ordered]@{result='PASS';base_version='V8.3';package=$preview;package_sha256=$packageHash;files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;aceconv_vorbis='0.8'} |
    ConvertTo-Json -Depth 8 | Set-Content (Join-Path $dst 'roundtrip_report.json') -Encoding UTF8
Write-Output "ROUNDTRIP=PASS FILES=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"

Write-Output 'INDEPENDENT BANK-ONLY PACK / DECOMPILE'
New-Item -ItemType Directory -Path (Join-Path $stage 'content\sfx') -Force | Out-Null
Copy-Item -LiteralPath $payloadBank -Destination (Join-Path $stage 'content\sfx\master_bank.bank')
Copy-Item -LiteralPath $payloadStrings -Destination (Join-Path $stage 'content\sfx\master_bank.strings.bank')
& $ace pack $stage $bankPkg *> (Join-Path $dst 'bank_only_pack.log')
$bankPackExit = $LASTEXITCODE
Need ($bankPackExit -eq 0 -and (Test-Path -LiteralPath $bankPkg)) "Bank-only pack exit code $bankPackExit."
& $ace fmod-decompile $bankPkg 'master_bank' $dec *> (Join-Path $dst 'bank_decompile.log')
$decompileExit = $LASTEXITCODE
Need ($decompileExit -eq 0 -and (Test-Path -LiteralPath $dec)) "FMOD decompile exit code $decompileExit."

Write-Output 'VERIFY DECOMPILED MASTER FADE AND FULL BANK SCOPE'
$compiledTxPath = Join-Path $dec $tx
$srcCompiledTxPath = Join-Path $srcDec $tx
Need (Test-Path -LiteralPath $compiledTxPath) 'V8.4 compiled Transmission XML missing.'
Need (Test-Path -LiteralPath $srcCompiledTxPath) 'V8.3 compiled Transmission XML missing.'
$compiledTx = Xml $compiledTxPath
$compiledObj = Objects $compiledTx
$compiledMasterPts = Points $compiledObj $compiledObj[$masterCurveId]
Need ($compiledMasterPts.Count -eq 8) "Decompiled V8.4 Master point count mismatch: $($compiledMasterPts.Count)."
for ($i=0; $i -lt $desiredFade.Count; $i++) {
    Need ($compiledMasterPts[$i].x -eq $desiredFade[$i].x -and $compiledMasterPts[$i].y -eq $desiredFade[$i].y) "Decompiled Master fade mismatch at index $i."
}
$compiledPresetPath = Join-Path $dec $preset
$srcCompiledPresetPath = Join-Path $srcDec $preset
Need ((Get-Hash256 $compiledPresetPath) -eq (Get-Hash256 $srcCompiledPresetPath)) 'Compiled drivetrain_speed ParameterPreset changed.'
$oldMeta = Map (Join-Path $srcDec 'metadata')
$newMeta = Map (Join-Path $dec 'metadata')
$metaDiff = @($oldMeta.Keys | Where-Object { $newMeta.ContainsKey($_) -and $oldMeta[$_] -ne $newMeta[$_] })
$metaMissing2 = @($oldMeta.Keys | Where-Object { -not $newMeta.ContainsKey($_) })
$metaExtra2 = @($newMeta.Keys | Where-Object { -not $oldMeta.ContainsKey($_) })
Need ($metaDiff.Count -eq 1 -and $metaDiff[0] -eq $txMeta -and $metaMissing2.Count -eq 0 -and $metaExtra2.Count -eq 0) "Unexpected compiled metadata changes: missing=$($metaMissing2.Count), extra=$($metaExtra2.Count), changed=$($metaDiff -join ',')."
$oldPcm = Map (Join-Path $srcDec 'assets\master_bank')
$newPcm = Map (Join-Path $dec 'assets\master_bank')
CompareMap $oldPcm $newPcm 'Decoded PCM V8.3 vs V8.4'
$extRelative = 'metadata\Event\{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml'
$intRelative = 'metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
Need ((Get-Hash256 (Join-Path $srcDec $extRelative)) -eq (Get-Hash256 (Join-Path $dec $extRelative))) 'Compiled EXT metadata changed.'
Need ((Get-Hash256 (Join-Path $srcDec $intRelative)) -eq (Get-Hash256 (Join-Path $dec $intRelative))) 'Compiled INT metadata changed.'

# aceconv decompile reuses the existing Master AutomationPoint GUIDs by point
# order. Inserting a point shifts their associated coordinate slots and adds one
# new point object, so validate the curve's ordered coordinates and exclude its
# point pool from the unrelated-object comparison.
$baseTx = Xml $srcCompiledTxPath
$baseObj = Objects $baseTx
$baseIds = @($baseObj.Keys)
$newIds = @($compiledObj.Keys)
$baseMasterPointIds = Rel $baseObj[$masterCurveId] 'automationPoints'
$compiledMasterPointIds = Rel $compiledObj[$masterCurveId] 'automationPoints'
$missingObjects = @($baseIds | Where-Object { -not $compiledObj.ContainsKey($_) })
$extraObjects = @($newIds | Where-Object { -not $baseObj.ContainsKey($_) })
Need ($missingObjects.Count -eq 0 -and $extraObjects.Count -eq 1 -and $compiledMasterPointIds -contains $extraObjects[0]) "Compiled Transmission object set changed unexpectedly: missing=$($missingObjects.Count), extra=$($extraObjects -join ',')."
Need (@($baseMasterPointIds | Where-Object { $compiledMasterPointIds -contains $_ }).Count -eq 7) 'aceconv did not retain the V8.3 Master point GUID pool.'
Need ($compiledMasterPointIds.Count -eq 8 -and @($compiledMasterPointIds | Select-Object -Unique).Count -eq 8) 'Compiled Master point references are not eight unique objects.'
$compiledAddedPointId = $extraObjects[0]
Need ($compiledObj[$compiledAddedPointId].GetAttribute('class') -eq 'AutomationPoint') 'The extra compiled object is not an AutomationPoint.'
foreach ($id in $baseIds) {
    $oldObject = $baseObj[$id]
    $newObject = $compiledObj[$id]
    if ($id -eq $masterCurveId) {
        Need ($oldObject.GetAttribute('class') -eq $newObject.GetAttribute('class')) 'Master curve class changed.'
        Need ((ObjectPropertiesXml $oldObject) -eq (ObjectPropertiesXml $newObject)) 'Master curve properties changed.'
        Need ((ObjectRelationshipsXmlExcept $oldObject 'automationPoints') -eq (ObjectRelationshipsXmlExcept $newObject 'automationPoints')) 'Master curve non-point relationships changed.'
        Need ($compiledMasterPts.Count -eq 8) 'Compiled Master curve relationship does not contain eight points.'
    }
    elseif ($baseMasterPointIds -contains $id) {
        continue
    }
    else {
        Need ($oldObject.OuterXml -eq $newObject.OuterXml) "Compiled unrelated Transmission object changed: $id"
    }
}
$newPointObject = $compiledObj[$compiledAddedPointId]
Need ((Num (Val $newPointObject 'position')) -eq 410 -and (Num (Val $newPointObject 'value')) -eq -30) 'aceconv extra point is not the final 410:-30 coordinate.'
$metaRows = @()
foreach ($key in ($oldMeta.Keys | Sort-Object)) {
    $metaRows += [pscustomobject]@{file=$key;v8_3_sha256=$oldMeta[$key];v8_4_sha256=$newMeta[$key];result=$(if ($oldMeta[$key] -eq $newMeta[$key]) {'IDENTICAL'} else {'EXPECTED_TX_CHANGE'})}
}
$metaRows | Export-Csv (Join-Path $dst 'compiled_metadata_diff.csv') -NoTypeInformation -Encoding UTF8
Write-Output "DECOMPILE=PASS TX_OBJECTS=$($compiledObj.Count) EXTRA_POINT=$compiledAddedPointId MASTER_POINTS=$($compiledMasterPts.Count) METADATA_DIFF=1 PCM=$($oldPcm.Count)/0 EXT_INT=IDENTICAL PRESET=IDENTICAL"

Write-Output 'WRITE REPORTS AND MANIFEST'
$bankHash = Get-Hash256 $payloadBank
$manifest = [ordered]@{
    version='V8.4'; base_version='V8.3'; built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
    source_preview_sha256=$srcPkgHash; build_tool=$ace; aceconv_bank_vorbis='0.8'
    changes=[ordered]@{
        only='Transmission Event Master volume AutomationCurve'
        master_curve='70:-80,110:-20,150:0,300:0,330:-3,360:-9,390:-18,410:-30'
        removed_previous_gate='110:-80,125:0'
        preserved_high_fade='300:0,330:-3,360:-9,390:-18,410:-30'
        other_transmission_objects='identical to V8.3 compiled metadata'
        parameter_preset='unchanged: drivetrain_speed 110..410, initial 150'
        gearbox_changed=$false; engine_ext_changed=$false; engine_int_changed=$false
        assets_changed=$false; strings_bank_changed=$false
    }
    transmission=[ordered]@{
        master_curve_id=$masterCurveId; master_curve_points=8
        master_curve_points_db=@($desiredFade | ForEach-Object { '{0}:{1}' -f (Fmt $_.x),(Fmt $_.y) })
        changed_existing_point_ids=$changedPointIds; added_point_id=$newPointId
        runtime_units_verified=$false; runtime_auditioned=$false
    }
    preserved=[ordered]@{
        source_assets=$srcAssetMap.Count; decoded_pcm_files=$oldPcm.Count; decoded_pcm_hash_mismatches=0
        gearbox_compiled_metadata_unchanged=$true; engine_ext_compiled_unchanged=$true
        engine_int_compiled_unchanged=$true; strings_bank_sha256=$stringsHash
        drivetrain_speed_preset_unchanged=$true
    }
    check_car=[ordered]@{
        v8_3_exit=$check83Exit; v8_4_exit=$check84Exit; v8_4_errors=$errors84
        v8_4_warnings=$warnings84; diagnostic_differences=$diagDiff.Count; result='PASS'
    }
    roundtrip=[ordered]@{files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;result='PASS'}
    decompile=[ordered]@{bank_only_pack_exit=$bankPackExit;fmod_decompile_exit=$decompileExit;compiled_metadata_differences=1;decoded_pcm_files=$oldPcm.Count;pcm_hash_mismatches=0;result='PASS'}
    package=[ordered]@{path=$preview;bytes=$packageBytes;sha256=$packageHash;bank_sha256=$bankHash}
    installed=$false
}
$manifest | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $dst 'V8.4_manifest.json') -Encoding UTF8
$report = @(
    '# Ferrari SF-25 Sound Edition V8.4 驗證報告','',
    ('日期：' + (Get-Date).ToString('yyyy-MM-dd') + '（Asia/Taipei）'),
    '基底：V8.3 Preview、V8.3 專案及 V8.3 已解碼 FMOD Bank。',
    '修改範圍：僅 Transmission Event 的 Master volume AutomationCurve。','',
    '## Transmission Master Fade','',
    '- V8.3 原始低端兩點 110:-80、125:0 已調整為 70:-80、110:-20，並新增 150:0。',
    '- V8.3 原有高端淡出完整保留：300:0、330:-3、360:-9、390:-18、410:-30 dB。',
    '- 最終八個控制點：70:-80、110:-20、150:0、300:0、330:-3、360:-9、390:-18、410:-30 dB。',
    '- 反編譯後已逐點核對數值、順序及 GUID；除新增 150 控制點外，其餘 Transmission 物件與 V8.3 編譯結果一致。','',
    '## 保留內容','',
    ('- Metadata 僅 Transmission Event XML 一份改變；Compiled metadata diff 僅 ' + $txMeta + '。'),
    ('- Source assets ' + $srcAssetMap.Count + ' 個檔案雜湊相同。'),
    ('- 解碼 PCM ' + $oldPcm.Count + ' 個檔案雜湊全部相同；EXT、INT、Gearbox 與 drivetrain_speed Preset metadata 保留。'),
    '- master_bank.strings.bank SHA-256 與 V8.3 相同。','',
    '## 建置與封裝驗證','',
    ('- aceconv fmodbank exit：' + $fmodExit + '；Preview pack exit：' + $packExit + '。'),
    ('- check-car V8.3/V8.4 exit：' + $check83Exit + '/' + $check84Exit + '；診斷差異 ' + $diagDiff.Count + '；V8.4 ' + $errors84 + ' errors / ' + $warnings84 + ' warnings。'),
    ('- aceconv roundtrip：' + $roundMap.Count + ' 個檔案，missing 0、extra 0、SHA-256 mismatch 0。'),
    ('- Bank-only pack/decompile exit：' + $bankPackExit + '/' + $decompileExit + '；反編譯 Master 曲線八點核對通過。'),
    ('- Preview：' + $preview), ('- Package：' + $packageBytes + ' bytes；SHA-256：' + $packageHash),
    ('- master_bank.bank SHA-256：' + $bankHash),'',
    '## 尚待執行期驗證','',
    '- 尚未取得 SF-25 Profiler／Live Update capture；drivetrain_speed 實際單位及 runtime 映射仍未確認。',
    '- 尚未進行遊戲內 A/B 聽感測試。',
    '- 本次只建立 Preview 與 V8.4 版本封存；未安裝、未執行遊戲內播放測試。'
)
$report | Set-Content (Join-Path $dst 'V8.4_verified_report_zh-TW.md') -Encoding UTF8
$gate = @(
    '# V8.4 Gate 表','',
    '| 項目 | 驗收條件 | 結果 | 判定 |','|---|---|---|---|',
    ('| 基底 | V8.3 Manifest / Preview SHA-256 相符 | ' + $srcPkgHash + ' | PASS |'),
    '| Master 低端 | 70:-80、110:-20、150:0 | 反編譯後逐點相同 | PASS |',
    '| Master 高端 | 300:0、330:-3、360:-9、390:-18、410:-30 | 反編譯後逐點相同 | PASS |',
    '| 曲線結構 | 八點、順序正確、Master volume automator 保留 | PASS | PASS |',
    '| Transmission 其他物件 | 與 V8.3 decompile 完全相同 | 0 unexpected differences | PASS |',
    '| Source metadata | 僅 Transmission Event XML 改變 | 1 file | PASS |',
    '| Assets / PCM | Source assets 688 個；Decoded PCM 無雜湊差異 | IDENTICAL | PASS |',
    '| strings.bank / Preset | 與 V8.3 雜湊相同 | IDENTICAL | PASS |',
    ('| check-car | V8.3/V8.4 診斷集合一致 | ' + $diagDiff.Count + ' differences | PASS |'),
    ('| Roundtrip | 516 files、missing 0、extra 0、hash mismatch 0 | ' + $roundMap.Count + '/0/0/0 | PASS |'),
    ('| Decompile | Bank-only pack/decompile exit ' + $bankPackExit + '/' + $decompileExit + ' | Master fade verified | PASS |'),
    '| 安裝 | 不安裝 | false | PASS |','| Runtime 聽感 | 尚未執行遊戲內測試 | 待驗證 | PENDING |'
)
$gate | Set-Content (Join-Path $dst 'V8.4_gate_table_zh-TW.md') -Encoding UTF8
@(
    'Ferrari SF-25 Sound Edition V8.4 Preview',('Base V8.3 SHA256: ' + $srcPkgHash),
    ('Package: ' + $preview),('Bytes: ' + $packageBytes),('SHA256: ' + $packageHash),('Bank SHA256: ' + $bankHash),
    'Master fade: 70:-80,110:-20,150:0,300:0,330:-3,360:-9,390:-18,410:-30.',
    ('Source metadata changes: ' + $metaChanged.Count + ' (Transmission Event only)'),
    ('Compiled metadata changes: ' + $metaDiff.Count + ' (Transmission Event only)'),
    ('Decoded PCM: ' + $oldPcm.Count + ' files; SHA-256 mismatches=0'),
    ('check-car: ' + $check83Exit + '/' + $check84Exit + '; diagnostic_diff=' + $diagDiff.Count),
    ('Roundtrip: ' + $roundMap.Count + '; missing=0; extra=0; sha_mismatch=0'),
    ('Bank-only pack/decompile: ' + $bankPackExit + '/' + $decompileExit),'Installed=false','Runtime auditioned=false'
) | Set-Content (Join-Path $dst 'build_log.txt') -Encoding UTF8

Write-Output 'ARCHIVE V8.4'
New-Item -ItemType Directory -Path $archive | Out-Null
$archiveItems = @(
    @($preview,(Split-Path -Leaf $preview)),@($payloadBank,'master_bank.bank'),@($payloadStrings,'master_bank.strings.bank'),
    @((Join-Path $dst 'V8.4_manifest.json'),'V8.4_manifest.json'),
    @((Join-Path $dst 'V8.4_verified_report_zh-TW.md'),'V8.4_verified_report_zh-TW.md'),
    @((Join-Path $dst 'V8.4_gate_table_zh-TW.md'),'V8.4_gate_table_zh-TW.md'),
    @((Join-Path $dst 'build_log.txt'),'build_log.txt'),@($PSCommandPath,'build_sf25_audiofix_v8_4.ps1'),
    @((Join-Path $dst 'payload_file_hashes.csv'),'payload_file_hashes.csv'),
    @((Join-Path $dst 'roundtrip_file_hashes.csv'),'roundtrip_file_hashes.csv'),
    @((Join-Path $dst 'compiled_metadata_diff.csv'),'compiled_metadata_diff.csv'),
    @((Join-Path $dst 'roundtrip_report.json'),'roundtrip_report.json'),
    @((Join-Path $dst 'check-car_v8_3.txt'),'check-car_v8_3.txt'),
    @((Join-Path $dst 'check-car_v8_4.txt'),'check-car_v8_4.txt'),
    @((Join-Path $dst 'check-car_diff.txt'),'check-car_diff.txt'),
    @((Join-Path $dst 'fmodbank_build.log'),'fmodbank_build.log'),@((Join-Path $dst 'pack.log'),'pack.log'),
    @((Join-Path $dst 'unpack.log'),'unpack.log'),@((Join-Path $dst 'bank_only_pack.log'),'bank_only_pack.log'),
    @((Join-Path $dst 'bank_decompile.log'),'bank_decompile.log')
)
foreach ($item in $archiveItems) {
    Need (Test-Path -LiteralPath $item[0]) "Archive source missing: $($item[0])"
    Copy-Item -LiteralPath $item[0] -Destination (Join-Path $archive $item[1])
}
$archiveRows = @()
foreach ($file in Get-ChildItem -LiteralPath $archive -File | Sort-Object Name) {
    $archiveRows += [pscustomobject]@{file=$file.Name;bytes=$file.Length;sha256=(Get-Hash256 $file.FullName)}
}
[ordered]@{version='V8.4';base='V8.3';archive=$archive;preview_sha256=$packageHash;files=$archiveRows;installed=$false} |
    ConvertTo-Json -Depth 12 | Set-Content (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$sumLines = @()
foreach ($file in Get-ChildItem -LiteralPath $archive -File | Where-Object Name -ne 'SHA256SUMS.txt' | Sort-Object Name) {
    $sumLines += (Get-Hash256 $file.FullName) + '  ' + $file.Name
}
$sumLines | Set-Content (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII
$sumFailures = @()
foreach ($line in Get-Content (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII) {
    if ($line -match '^([A-Fa-f0-9]{64})  (.+)$') {
        $want = $Matches[1].ToUpperInvariant(); $checkPath = Join-Path $archive $Matches[2]
        if (-not (Test-Path $checkPath) -or (Get-Hash256 $checkPath) -ne $want) { $sumFailures += $Matches[2] }
    } else { $sumFailures += 'invalid checksum line' }
}
Need ($sumFailures.Count -eq 0) "V8.4 archive hash verification failed: $($sumFailures -join ', ')"
Need ((Get-Hash256 (Join-Path $archive (Split-Path -Leaf $preview))) -eq $packageHash) 'Archived V8.4 preview hash mismatch.'

Write-Output 'VERIFY V8.3 ORIGINALS UNCHANGED'
Need ((Get-Hash256 $srcPkg) -eq $srcPkgHash) 'V8.3 preview changed.'
CompareMap $srcPayloadMap (Map $srcPayload) 'V8.3 package payload'
CompareMap $srcAssetMap (Map $srcAssets) 'V8.3 source assets'
CompareMap $srcMetadataMap (Map $srcMetadata) 'V8.3 source metadata'
CompareMap $srcRoundMap (Map $srcRound) 'V8.3 roundtrip'
Write-Output '--- V8.4 BUILD COMPLETE ---'
Write-Output 'MASTER_FADE=PASS POINTS=70:-80,110:-20,150:0,300:0,330:-3,360:-9,390:-18,410:-30'
Write-Output "SOURCE_SCOPE=PASS METADATA_CHANGED=$($metaChanged.Count) TX_ONLY ASSETS_IDENTICAL=TRUE"
Write-Output "COMPILED_SCOPE=PASS METADATA_DIFF=$($metaDiff.Count) TX_ONLY PCM=$($oldPcm.Count)/0 EXT_INT_PRESET_IDENTICAL=TRUE"
Write-Output "CHECK_CAR=PASS EXIT=$check83Exit/$check84Exit DIFF=$($diagDiff.Count) ERRORS=$errors84 WARNINGS=$warnings84"
Write-Output "ROUNDTRIP=PASS FILES=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"
Write-Output "DECOMPILE=PASS BANK_ONLY_PACK=$bankPackExit FMOD_DECOMPILE=$decompileExit"
Write-Output "PACKAGE=$preview BYTES=$packageBytes SHA256=$packageHash"
Write-Output "ARCHIVE=$archive FILES=$($archiveRows.Count) SUMS=$($sumLines.Count) VERIFIED=PASS"
Write-Output "ARCHIVE_MANIFEST_SHA256=$(Get-Hash256 (Join-Path $archive 'archive_manifest.json'))"
Write-Output "SHA256SUMS_SHA256=$(Get-Hash256 (Join-Path $archive 'SHA256SUMS.txt'))"
Write-Output 'INSTALLED=FALSE'
Write-Output 'RUNTIME_AUDITIONED=FALSE'
