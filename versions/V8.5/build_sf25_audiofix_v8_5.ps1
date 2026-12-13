$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) { $PSNativeCommandUseErrorActionPreference = $false }
$work = Join-Path (Get-Location).Path 'work'
$src = Join-Path $work 'sf25_audiofix_v8_4_project'
$srcPkg = Join-Path $work 'SF25_Experience_audiofix_v8_4_preview.kspkg'
$srcRound = Join-Path $work 'sf25_audiofix_v8_4_roundtrip'
$srcDec = Join-Path $work 'v8_4_bank_decompiled'
$srcArchive = 'D:\SF-25 Experience\versions\V8.4'
$dst = Join-Path $work 'sf25_audiofix_v8_5_project'
$preview = Join-Path $work 'SF25_Experience_audiofix_v8_5_preview.kspkg'
$fmod = Join-Path $work 'sf25_audiofix_v8_5_fmodbank'
$round = Join-Path $work 'sf25_audiofix_v8_5_roundtrip'
$stage = Join-Path $work 'v8_5_bank_stage'
$bankPkg = Join-Path $work 'v8_5_bank_only.kspkg'
$dec = Join-Path $work 'v8_5_bank_decompiled'
$archive = 'D:\SF-25 Experience\versions\V8.5'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$tx = 'metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$txMeta = 'Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$preset = 'metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
$curveId = '{e3cc5229-fa80-4ed6-8274-eae8f1d118a2}'
$masterId = '{aca3a575-47e8-4a95-916e-775fdcb19fe0}'
$want = @(
 [pscustomobject]@{x=0.0;y=-80.0}, [pscustomobject]@{x=70.0;y=-20.0},
 [pscustomobject]@{x=150.0;y=0.0}, [pscustomobject]@{x=300.0;y=0.0},
 [pscustomobject]@{x=330.0;y=-3.0}, [pscustomobject]@{x=360.0;y=-9.0},
 [pscustomobject]@{x=390.0;y=-18.0}, [pscustomobject]@{x=410.0;y=-30.0}
)
function Need([bool]$ok,[string]$message) { if (-not $ok) { throw $message } }
function Get-FileHash256([string]$path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant() }
function Get-Map([string]$root) {
 Need (Test-Path -LiteralPath $root) "Map root missing: $root"
 $result = @{}
 foreach ($file in Get-ChildItem -LiteralPath $root -File -Recurse) {
  $relative = $file.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\')
  $result[$relative] = Get-FileHash256 $file.FullName
 }
 return ,$result
}
function Assert-MapEqual($before,$after,[string]$label) {
 $missing = @($before.Keys | Where-Object { -not $after.ContainsKey($_) })
 $extra = @($after.Keys | Where-Object { -not $before.ContainsKey($_) })
 $changed = @($before.Keys | Where-Object { $after.ContainsKey($_) -and $before[$_] -ne $after[$_] })
 Need ($missing.Count -eq 0 -and $extra.Count -eq 0 -and $changed.Count -eq 0) "$label mismatch: missing=$($missing.Count), extra=$($extra.Count), changed=$($changed.Count)"
}
function Read-Xml([string]$path) {
 $doc = New-Object System.Xml.XmlDocument
 $doc.PreserveWhitespace = $true
 $doc.Load((Resolve-Path -LiteralPath $path))
 return $doc
}
function Save-Xml($doc,[string]$path) {
 $settings = New-Object System.Xml.XmlWriterSettings
 $settings.Encoding = New-Object System.Text.UTF8Encoding($false)
 $settings.Indent = $false
 $settings.NewLineHandling = [System.Xml.NewLineHandling]::None
 $writer = [System.Xml.XmlWriter]::Create($path,$settings)
 try { $doc.Save($writer) } finally { $writer.Dispose() }
}
function Get-ObjectMap($doc) {
 $result = @{}
 foreach ($obj in $doc.SelectNodes('/objects/object')) { $result[$obj.GetAttribute('id')] = $obj }
 return ,$result
}
function Get-Value($obj,[string]$name) {
 $node = $obj.SelectSingleNode("property[@name='$name']/value")
 if ($null -eq $node) { throw "Missing property $name on $($obj.GetAttribute('id'))" }
 return [string]$node.InnerText
}
function Set-Value($obj,[string]$name,[string]$value) {
 $node = $obj.SelectSingleNode("property[@name='$name']/value")
 if ($null -eq $node) { throw "Missing property $name on $($obj.GetAttribute('id'))" }
 $node.InnerText = $value
}
function Get-RelationshipIds($obj,[string]$name) {
 $node = $obj.SelectSingleNode("relationship[@name='$name']")
 if ($null -eq $node) { return ,@() }
 $ids = @()
 foreach ($entry in $node.SelectNodes('destination')) { $ids += $entry.InnerText.Trim() }
 return ,$ids
}
function Get-Number([string]$value) { [double]::Parse($value,[Globalization.CultureInfo]::InvariantCulture) }
function Format-Number([double]$value) { $value.ToString('R',[Globalization.CultureInfo]::InvariantCulture) }
function Get-CurvePoints($objMap,$curve) {
 $result = @()
 foreach ($id in (Get-RelationshipIds $curve 'automationPoints')) {
  Need ($objMap.ContainsKey($id)) "Missing AutomationPoint $id"
  $point = $objMap[$id]
  $result += [pscustomobject]@{id=$id;x=(Get-Number (Get-Value $point 'position'));y=(Get-Number (Get-Value $point 'value'))}
 }
 return ,$result
}
function Get-InterpolatedValue($points,[double]$x) {
 for ($i=0; $i -lt $points.Count; $i++) {
  if ($points[$i].x -eq $x) { return [double]$points[$i].y }
  if ($i -lt ($points.Count - 1) -and $x -gt $points[$i].x -and $x -lt $points[$i+1].x) {
   $a = $points[$i]; $b = $points[$i+1]
   $t = ($x - $a.x) / ($b.x - $a.x)
   return ([double]$a.y + (($b.y - $a.y) * $t))
  }
 }
 throw "Cannot interpolate x=$x outside Master curve."
}
function Get-PropertiesXml($obj) { (@($obj.SelectNodes('property') | ForEach-Object { $_.OuterXml }) -join '') }
function Get-NonPointRelationshipsXml($obj) {
 (@($obj.SelectNodes('relationship') | Where-Object { $_.GetAttribute('name') -ne 'automationPoints' } | ForEach-Object { $_.OuterXml }) -join '')
}

Write-Output 'V8.5 PREFLIGHT'
foreach ($path in @($src,$srcPkg,$srcRound,$srcDec,(Join-Path $src 'V8.4_manifest.json'),$ace,(Join-Path $srcArchive 'SHA256SUMS.txt'))) {
 Need (Test-Path -LiteralPath $path) "Required V8.4 input missing: $path"
}
foreach ($path in @($dst,$preview,$fmod,$round,$stage,$bankPkg,$dec,$archive)) {
 Need (-not (Test-Path -LiteralPath $path)) "Output exists; refusing overwrite: $path"
}
$srcManifest = Get-Content -LiteralPath (Join-Path $src 'V8.4_manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Need ($srcManifest.version -eq 'V8.4' -and $srcManifest.base_version -eq 'V8.3') 'V8.4 source manifest identity mismatch.'
$srcPkgHash = Get-FileHash256 $srcPkg
$srcPkgBytes = (Get-Item -LiteralPath $srcPkg).Length
$archivedBasePkg = Join-Path $srcArchive (Split-Path -Leaf $srcPkg)
Need ($srcManifest.package.sha256 -eq $srcPkgHash -and $srcManifest.package.bytes -eq $srcPkgBytes) 'V8.4 workspace package/manifest mismatch.'
Need ((Get-FileHash256 $archivedBasePkg) -eq $srcPkgHash) 'V8.4 archive package hash mismatch.'
Need ((Get-Item -LiteralPath $srcPkg).LastWriteTimeUtc -eq (Get-Item -LiteralPath $archivedBasePkg).LastWriteTimeUtc) 'V8.4 archive/source timestamp mismatch.'
$baseSumBad = @()
foreach ($line in Get-Content -LiteralPath (Join-Path $srcArchive 'SHA256SUMS.txt') -Encoding ASCII) {
 Need ($line -match '^([A-Fa-f0-9]{64})  (.+)$') 'Malformed V8.4 SHA256SUMS line.'
 $expected = $Matches[1].ToUpperInvariant()
 $target = Join-Path $srcArchive $Matches[2]
 Need (Test-Path -LiteralPath $target) "Missing V8.4 archive file: $target"
 if ((Get-FileHash256 $target) -ne $expected) { $baseSumBad += $Matches[2] }
}
Need ($baseSumBad.Count -eq 0) "V8.4 archive checksum failures: $($baseSumBad -join ',')"
$srcPayload = Join-Path $src '_package_payload'
$srcAssets = Join-Path $src 'assets'
$srcMetadata = Join-Path $src 'metadata'
$basePayloadMap = Get-Map $srcPayload
$baseAssetMap = Get-Map $srcAssets
$baseMetadataMap = Get-Map $srcMetadata
$baseRoundMap = Get-Map $srcRound
Need ($basePayloadMap.Count -eq 516 -and $baseRoundMap.Count -eq 516) 'V8.4 payload/roundtrip file count is not 516.'
Assert-MapEqual $basePayloadMap $baseRoundMap 'V8.4 payload vs roundtrip'
Need ($baseAssetMap.Count -eq 688) "V8.4 source assets should contain 688 files; found $($baseAssetMap.Count)."
$baseStringsHash = $basePayloadMap['content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank']

Write-Output 'VALIDATE V8.4 MASTER CURVE AND POSITION 190 REFERENCE'
$srcTx = Read-Xml (Join-Path $src $tx)
$srcObj = Get-ObjectMap $srcTx
Need ($srcObj.ContainsKey($curveId) -and $srcObj.ContainsKey($masterId)) 'V8.4 Master curve or EventMixerMaster missing.'
$srcPoints = Get-CurvePoints $srcObj $srcObj[$curveId]
$basePoints = @(
 [pscustomobject]@{x=70.0;y=-80.0}, [pscustomobject]@{x=110.0;y=-20.0},
 [pscustomobject]@{x=150.0;y=0.0}, [pscustomobject]@{x=300.0;y=0.0},
 [pscustomobject]@{x=330.0;y=-3.0}, [pscustomobject]@{x=360.0;y=-9.0},
 [pscustomobject]@{x=390.0;y=-18.0}, [pscustomobject]@{x=410.0;y=-30.0}
)
Need ($srcPoints.Count -eq 8) 'V8.4 Master point count mismatch.'
for ($i=0; $i -lt 8; $i++) {
 Need ($srcPoints[$i].x -eq $basePoints[$i].x -and $srcPoints[$i].y -eq $basePoints[$i].y) "Unexpected V8.4 Master point at index $i."
}
$level190 = Get-InterpolatedValue $srcPoints 190.0
Need ($level190 -eq 0.0 -and $srcPoints[2].y -eq $level190) "V8.4 position 190 reference level is $level190 dB."
$masterOwnsCurve = $false
foreach ($automatorId in (Get-RelationshipIds $srcObj[$masterId] 'automators')) {
 Need ($srcObj.ContainsKey($automatorId)) "V8.4 Master automator missing: $automatorId"
 $automator = $srcObj[$automatorId]
 if ((Get-Value $automator 'nameOfPropertyBeingAutomated') -eq 'volume' -and ((Get-RelationshipIds $automator 'automationCurves') -contains $curveId)) { $masterOwnsCurve = $true }
}
Need $masterOwnsCurve 'Master volume curve is not attached to EventMixerMaster.'
Write-Output "V8_4_BASE=PASS PACKAGE_SHA256=$srcPkgHash PAYLOAD=$($basePayloadMap.Count) ASSETS=$($baseAssetMap.Count) LEVEL190=$(Format-Number $level190)dB"

Write-Output 'CLONE V8.4 PROJECT AND MOVE TWO EXISTING POINTS'
New-Item -ItemType Directory -Path $dst | Out-Null
foreach ($folder in @('assets','metadata','_bank','_package_payload')) {
 Copy-Item -LiteralPath (Join-Path $src $folder) -Destination $dst -Recurse
}
Copy-Item -LiteralPath (Join-Path $src 'master_bank.fspro') -Destination $dst
$dstTxPath = Join-Path $dst $tx
$dstTx = Read-Xml $dstTxPath
$dstObj = Get-ObjectMap $dstTx
$pointIds = Get-RelationshipIds $dstObj[$curveId] 'automationPoints'
Need ($pointIds.Count -eq 8) 'V8.4 Master automationPoints relationship is not eight points.'
$firstPoint = $dstObj[$pointIds[0]]
$secondPoint = $dstObj[$pointIds[1]]
Need ((Get-Number (Get-Value $firstPoint 'position')) -eq 70 -and (Get-Number (Get-Value $firstPoint 'value')) -eq -80) 'Unexpected V8.4 first point.'
Need ((Get-Number (Get-Value $secondPoint 'position')) -eq 110 -and (Get-Number (Get-Value $secondPoint 'value')) -eq -20) 'Unexpected V8.4 second point.'
Set-Value $firstPoint 'position' '0'
Set-Value $secondPoint 'position' '70'
Save-Xml $dstTx $dstTxPath
$editTx = Read-Xml $dstTxPath
$editObj = Get-ObjectMap $editTx
$editPoints = Get-CurvePoints $editObj $editObj[$curveId]
Need ($editPoints.Count -eq 8) 'V8.5 Master curve must remain eight points.'
for ($i=0; $i -lt 8; $i++) {
 Need ($editPoints[$i].x -eq $want[$i].x -and $editPoints[$i].y -eq $want[$i].y) "V8.5 source curve mismatch at index $i."
}
$editAssetMap = Get-Map (Join-Path $dst 'assets')
Assert-MapEqual $baseAssetMap $editAssetMap 'V8.4/V8.5 source assets'
$editMetadataMap = Get-Map (Join-Path $dst 'metadata')
$metadataChanged = @($baseMetadataMap.Keys | Where-Object { $editMetadataMap.ContainsKey($_) -and $baseMetadataMap[$_] -ne $editMetadataMap[$_] })
$metadataMissing = @($baseMetadataMap.Keys | Where-Object { -not $editMetadataMap.ContainsKey($_) })
$metadataExtra = @($editMetadataMap.Keys | Where-Object { -not $baseMetadataMap.ContainsKey($_) })
Need ($metadataChanged.Count -eq 1 -and $metadataChanged[0] -eq $txMeta -and $metadataMissing.Count -eq 0 -and $metadataExtra.Count -eq 0) "Source metadata scope mismatch: changed=$($metadataChanged -join ',')."
Assert-MapEqual $basePayloadMap (Get-Map (Join-Path $dst '_package_payload')) 'V8.4/V8.5 pre-build payload'
$changedPointIds = @($pointIds[0],$pointIds[1])
Write-Output 'SOURCE_EDIT=PASS METADATA=TX_ONLY POINTS=8 NEW_POINTS=0'
Write-Output 'COMPILE V8.5 FMOD BANK'
$bankEnvHad = Test-Path Env:ACECONV_BANK_VORBIS
$bankEnvOld = $env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS = '0.8'
try {
 New-Item -ItemType Directory -Path $fmod | Out-Null
 & $ace fmodbank $dst $fmod *> (Join-Path $dst 'fmodbank_build.log')
 $fmodExit = $LASTEXITCODE
}
finally {
 if ($bankEnvHad) { $env:ACECONV_BANK_VORBIS = $bankEnvOld }
 else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
Need ($fmodExit -eq 0) "aceconv fmodbank exit code $fmodExit."
$builtBank = Get-ChildItem -LiteralPath $fmod -File -Recurse | Where-Object Name -eq 'master_bank_template.bank' | Select-Object -First 1
Need ($null -ne $builtBank -and $builtBank.Length -gt 0) 'Compiled master_bank_template.bank missing.'
$payload = Join-Path $dst '_package_payload'
$payloadBank = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
$payloadStrings = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
Copy-Item -LiteralPath $builtBank.FullName -Destination (Join-Path $dst '_bank\master_bank_template.bank') -Force
Copy-Item -LiteralPath $builtBank.FullName -Destination $payloadBank -Force
$stringsHash = Get-FileHash256 $payloadStrings
Need ($stringsHash -eq $baseStringsHash) 'V8.5 strings.bank changed from V8.4.'
$payloadMap = Get-Map $payload
$payloadChanged = @($basePayloadMap.Keys | Where-Object { $payloadMap.ContainsKey($_) -and $basePayloadMap[$_] -ne $payloadMap[$_] })
$payloadMissing = @($basePayloadMap.Keys | Where-Object { -not $payloadMap.ContainsKey($_) })
$payloadExtra = @($payloadMap.Keys | Where-Object { -not $basePayloadMap.ContainsKey($_) })
Need ($payloadMap.Count -eq 516 -and $payloadChanged.Count -eq 1 -and $payloadChanged[0] -eq 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank' -and $payloadMissing.Count -eq 0 -and $payloadExtra.Count -eq 0) 'Payload changes exceed master_bank.bank.'
$payloadRows = @()
foreach ($file in Get-ChildItem -LiteralPath $payload -File -Recurse | Sort-Object FullName) {
 $relative = $file.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\')
 $payloadRows += [pscustomobject]@{file=$relative;bytes=$file.Length;sha256=(Get-FileHash256 $file.FullName)}
}
$payloadRows | Export-Csv (Join-Path $dst 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8
$bankHash = Get-FileHash256 $payloadBank
Write-Output "FMODBANK=PASS EXIT=$fmodExit BANK_SHA256=$bankHash STRINGS_IDENTICAL=TRUE"

Write-Output 'PACK V8.5 PREVIEW'
$packEnvHad = Test-Path Env:ACECONV_BANK_VORBIS
$packEnvOld = $env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS = '0.8'
try {
 & $ace pack $payload $preview *> (Join-Path $dst 'pack.log')
 $packExit = $LASTEXITCODE
}
finally {
 if ($packEnvHad) { $env:ACECONV_BANK_VORBIS = $packEnvOld }
 else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
Need ($packExit -eq 0 -and (Test-Path -LiteralPath $preview)) "aceconv pack exit code $packExit."
$packageHash = Get-FileHash256 $preview
$packageBytes = (Get-Item -LiteralPath $preview).Length

Write-Output 'CHECK-CAR V8.4 BASELINE COMPARISON'
& $ace check-car $srcPkg *> (Join-Path $dst 'check-car_v8_4.txt')
$check84Exit = $LASTEXITCODE
& $ace check-car $preview *> (Join-Path $dst 'check-car_v8_5.txt')
$check85Exit = $LASTEXITCODE
$diag84 = @(Get-Content -LiteralPath (Join-Path $dst 'check-car_v8_4.txt') | Where-Object { $_ -match '^\s*(ERROR|warn)\b' } | ForEach-Object { $_.Trim() } | Sort-Object)
$diag85 = @(Get-Content -LiteralPath (Join-Path $dst 'check-car_v8_5.txt') | Where-Object { $_ -match '^\s*(ERROR|warn)\b' } | ForEach-Object { $_.Trim() } | Sort-Object)
$diagDiff = @(Compare-Object $diag84 $diag85 -CaseSensitive)
if ($diagDiff.Count -eq 0) { 'No diagnostic differences from V8.4.' | Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8 }
else { $diagDiff | Format-Table | Out-String | Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8 }
Need ($check84Exit -eq $check85Exit -and $diagDiff.Count -eq 0) "check-car V8.4/V8.5 mismatch: exit=$check84Exit/$check85Exit diff=$($diagDiff.Count)."
$errors85 = @($diag85 | Where-Object { $_ -match '^ERROR\b' }).Count
$warnings85 = @($diag85 | Where-Object { $_ -match '^warn\b' }).Count
Write-Output "CHECK_CAR=PASS EXIT=$check84Exit/$check85Exit ERRORS=$errors85 WARNINGS=$warnings85 DIFF=$($diagDiff.Count)"

Write-Output 'ACECONV FULL PACKAGE ROUNDTRIP'
& $ace unpack $preview $round *> (Join-Path $dst 'unpack.log')
$unpackExit = $LASTEXITCODE
Need ($unpackExit -eq 0 -and (Test-Path -LiteralPath $round)) "aceconv unpack exit code $unpackExit."
$roundMap = Get-Map $round
$missing = @($payloadMap.Keys | Where-Object { -not $roundMap.ContainsKey($_) })
$extra = @($roundMap.Keys | Where-Object { -not $payloadMap.ContainsKey($_) })
$mismatch = @($payloadMap.Keys | Where-Object { $roundMap.ContainsKey($_) -and $payloadMap[$_] -ne $roundMap[$_] })
Need ($roundMap.Count -eq 516 -and $missing.Count -eq 0 -and $extra.Count -eq 0 -and $mismatch.Count -eq 0) "Roundtrip failed: files=$($roundMap.Count) missing=$($missing.Count) extra=$($extra.Count) mismatch=$($mismatch.Count)."
$roundRows = @()
foreach ($key in ($roundMap.Keys | Sort-Object)) {
 $roundRows += [pscustomobject]@{file=$key;payload_sha256=$payloadMap[$key];unpacked_sha256=$roundMap[$key];result='IDENTICAL'}
}
$roundRows | Export-Csv (Join-Path $dst 'roundtrip_file_hashes.csv') -NoTypeInformation -Encoding UTF8
[ordered]@{result='PASS';base_version='V8.4';package=$preview;package_sha256=$packageHash;files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;aceconv_vorbis='0.8'} |
 ConvertTo-Json -Depth 8 | Set-Content (Join-Path $dst 'roundtrip_report.json') -Encoding UTF8
Write-Output "ROUNDTRIP=PASS FILES=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"

Write-Output 'INDEPENDENT BANK-ONLY PACK AND FMOD DECOMPILE'
New-Item -ItemType Directory -Path (Join-Path $stage 'content\sfx') -Force | Out-Null
Copy-Item -LiteralPath $payloadBank -Destination (Join-Path $stage 'content\sfx\master_bank.bank')
Copy-Item -LiteralPath $payloadStrings -Destination (Join-Path $stage 'content\sfx\master_bank.strings.bank')
& $ace pack $stage $bankPkg *> (Join-Path $dst 'bank_only_pack.log')
$bankPackExit = $LASTEXITCODE
Need ($bankPackExit -eq 0 -and (Test-Path -LiteralPath $bankPkg)) "Bank-only pack exit code $bankPackExit."
& $ace fmod-decompile $bankPkg 'master_bank' $dec *> (Join-Path $dst 'bank_decompile.log')
$decompileExit = $LASTEXITCODE
Need ($decompileExit -eq 0 -and (Test-Path -LiteralPath $dec)) "FMOD decompile exit code $decompileExit."

Write-Output 'INDEPENDENT DECOMPILE VERIFICATION'
$compiledTxPath = Join-Path $dec $tx
$baseCompiledTxPath = Join-Path $srcDec $tx
Need (Test-Path -LiteralPath $compiledTxPath) 'V8.5 compiled Transmission XML missing.'
Need (Test-Path -LiteralPath $baseCompiledTxPath) 'V8.4 compiled Transmission XML missing.'
$compiledTx = Read-Xml $compiledTxPath
$compiledObj = Get-ObjectMap $compiledTx
$compiledPoints = Get-CurvePoints $compiledObj $compiledObj[$curveId]
Need ($compiledPoints.Count -eq 8) 'Decompiled V8.5 Master point count is not eight.'
for ($i=0; $i -lt 8; $i++) {
 Need ($compiledPoints[$i].x -eq $want[$i].x -and $compiledPoints[$i].y -eq $want[$i].y) "Decompiled Master point mismatch at index $i."
}
$baseCompiledTx = Read-Xml $baseCompiledTxPath
$baseCompiledObj = Get-ObjectMap $baseCompiledTx
$basePointIds = Get-RelationshipIds $baseCompiledObj[$curveId] 'automationPoints'
$compiledPointIds = Get-RelationshipIds $compiledObj[$curveId] 'automationPoints'
Need ($basePointIds.Count -eq 8 -and $compiledPointIds.Count -eq 8) 'Compiled Master point count changed.'
Need (@($compiledPointIds | Select-Object -Unique).Count -eq 8) 'V8.5 compiled points contain duplicate references.'
$baseNonPointIds = @($baseCompiledObj.Keys | Where-Object { $basePointIds -notcontains $_ } | Sort-Object)
$newNonPointIds = @($compiledObj.Keys | Where-Object { $compiledPointIds -notcontains $_ } | Sort-Object)
Need (($baseNonPointIds -join '|') -eq ($newNonPointIds -join '|')) 'Compiled Transmission non-point object ID set changed.'
foreach ($id in $baseNonPointIds) {
 if ($id -eq $curveId) {
  Need ($baseCompiledObj[$id].GetAttribute('class') -eq $compiledObj[$id].GetAttribute('class')) 'Master curve class changed.'
  Need ((Get-PropertiesXml $baseCompiledObj[$id]) -eq (Get-PropertiesXml $compiledObj[$id])) 'Master curve properties changed.'
  Need ((Get-NonPointRelationshipsXml $baseCompiledObj[$id]) -eq (Get-NonPointRelationshipsXml $compiledObj[$id])) 'Master curve non-point relationships changed.'
 }
 else {
  Need ($baseCompiledObj[$id].OuterXml -eq $compiledObj[$id].OuterXml) "Unrelated compiled Transmission object changed: $id"
 }
}
$oldCompiledMeta = Get-Map (Join-Path $srcDec 'metadata')
$newCompiledMeta = Get-Map (Join-Path $dec 'metadata')
$compiledDiff = @($oldCompiledMeta.Keys | Where-Object { $newCompiledMeta.ContainsKey($_) -and $oldCompiledMeta[$_] -ne $newCompiledMeta[$_] })
$compiledMissing = @($oldCompiledMeta.Keys | Where-Object { -not $newCompiledMeta.ContainsKey($_) })
$compiledExtra = @($newCompiledMeta.Keys | Where-Object { -not $oldCompiledMeta.ContainsKey($_) })
Need ($compiledDiff.Count -eq 1 -and $compiledDiff[0] -eq $txMeta -and $compiledMissing.Count -eq 0 -and $compiledExtra.Count -eq 0) "Compiled metadata changes exceed Transmission Event XML: $($compiledDiff -join ',')."
$oldPcm = Get-Map (Join-Path $srcDec 'assets\master_bank')
$newPcm = Get-Map (Join-Path $dec 'assets\master_bank')
Assert-MapEqual $oldPcm $newPcm 'Decoded PCM V8.4/V8.5'
Need ($oldPcm.Count -eq 687) "Expected 687 decoded PCM files; found $($oldPcm.Count)."
$extRelative = 'metadata\Event\{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml'
$intRelative = 'metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
Need ((Get-FileHash256 (Join-Path $srcDec $extRelative)) -eq (Get-FileHash256 (Join-Path $dec $extRelative))) 'Compiled EXT metadata changed.'
Need ((Get-FileHash256 (Join-Path $srcDec $intRelative)) -eq (Get-FileHash256 (Join-Path $dec $intRelative))) 'Compiled INT metadata changed.'
Need ((Get-FileHash256 (Join-Path $srcDec $preset)) -eq (Get-FileHash256 (Join-Path $dec $preset))) 'Compiled drivetrain_speed preset changed.'
Write-Output "DECOMPILE=PASS MASTER_POINTS=8 NONPOINT_OBJECTS=$($baseNonPointIds.Count) METADATA_DIFF=1 PCM=$($oldPcm.Count)/0"
Write-Output 'RECHECK V8.4 SOURCE IMMUTABLE'
Need ((Get-FileHash256 $srcPkg) -eq $srcPkgHash) 'V8.4 preview package changed during V8.5 build.'
Assert-MapEqual $basePayloadMap (Get-Map $srcPayload) 'V8.4 payload after V8.5 build'
Assert-MapEqual $baseAssetMap (Get-Map $srcAssets) 'V8.4 assets after V8.5 build'
Assert-MapEqual $baseMetadataMap (Get-Map $srcMetadata) 'V8.4 metadata after V8.5 build'
Assert-MapEqual $baseRoundMap (Get-Map $srcRound) 'V8.4 roundtrip after V8.5 build'
Need ((Get-FileHash256 $archivedBasePkg) -eq $srcPkgHash) 'Archived V8.4 package changed.'

Write-Output 'WRITE V8.5 MANIFEST AND REPORTS'
$bankHash = Get-FileHash256 $payloadBank
$pointsText = @($want | ForEach-Object { '{0}:{1}' -f (Format-Number $_.x),(Format-Number $_.y) }) -join ','
$manifest = [ordered]@{
 version='V8.5';base_version='V8.4';built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
 source_preview_sha256=$srcPkgHash;source_preview_bytes=$srcPkgBytes;build_tool=$ace;aceconv_bank_vorbis='0.8'
 changes=[ordered]@{
  only='Transmission Event Master volume AutomationCurve'
  master_curve=$pointsText
  source_master_curve='70:-80,110:-20,150:0,300:0,330:-3,360:-9,390:-18,410:-30'
  position_190_reference_level_db=$level190;point_150_matches_position_190_level=$true
  moved_existing_points='first point 70->0; second point 110->70';added_point_count=0
  preserved_high_fade='300:0,330:-3,360:-9,390:-18,410:-30'
  parameter_preset_unchanged=$true;gearbox_changed=$false;engine_ext_changed=$false;engine_int_changed=$false
  assets_changed=$false;strings_bank_changed=$false
 }
 transmission=[ordered]@{
  master_curve_id=$curveId;master_curve_points=8
  master_curve_points_db=@($want | ForEach-Object { '{0}:{1}' -f (Format-Number $_.x),(Format-Number $_.y) })
  changed_existing_point_ids=$changedPointIds;added_point_count=0
  runtime_units_verified=$false;runtime_auditioned=$false
 }
 preserved=[ordered]@{
  source_assets=$baseAssetMap.Count;decoded_pcm_files=$oldPcm.Count;decoded_pcm_hash_mismatches=0
  transmission_nonpoint_objects_unchanged=$true;gearbox_compiled_metadata_unchanged=$true
  engine_ext_compiled_unchanged=$true;engine_int_compiled_unchanged=$true
  strings_bank_sha256=$stringsHash;drivetrain_speed_preset_unchanged=$true
 }
 check_car=[ordered]@{
  v8_4_exit=$check84Exit;v8_5_exit=$check85Exit;v8_5_errors=$errors85
  v8_5_warnings=$warnings85;diagnostic_differences=$diagDiff.Count;result='PASS'
 }
 roundtrip=[ordered]@{files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;result='PASS'}
 decompile=[ordered]@{
  bank_only_pack_exit=$bankPackExit;fmod_decompile_exit=$decompileExit
  compiled_metadata_differences=1;decoded_pcm_files=$oldPcm.Count;pcm_hash_mismatches=0;result='PASS'
 }
 package=[ordered]@{path=$preview;bytes=$packageBytes;sha256=$packageHash;bank_sha256=$bankHash}
 installed=$false
}
$manifest | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $dst 'V8.5_manifest.json') -Encoding UTF8
$manifest | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $dst 'build_manifest.json') -Encoding UTF8
$changes = [ordered]@{
 version='V8.5';base_version='V8.4';scope='僅 Transmission Event Master volume AutomationCurve'
 before=@('70:-80','110:-20','150:0','300:0','330:-3','360:-9','390:-18','410:-30')
 after=@('0:-80','70:-20','150:0','300:0','330:-3','360:-9','390:-18','410:-30')
 position_190_reference_level_db=$level190;point_150_matches_position_190_level=$true
 high_fade_preserved=@('300:0','330:-3','360:-9','390:-18','410:-30')
 other_changes=@();installed=$false;runtime_auditioned=$false
}
$changes | ConvertTo-Json -Depth 12 | Set-Content (Join-Path $dst 'changes.json') -Encoding UTF8
@(
 '# Ferrari SF-25 Sound Edition V8.5 Preview','',
 '- 基礎版本：V8.4。',
 '- 唯一修改：Transmission Event 的 Master volume AutomationCurve 前兩點改為 0:-80、70:-20。',
 '- 150 的音量等於 V8.4 曲線在 position 190 的插值音量（0 dB）。',
 '- 300 以上淡出保留：300:0、330:-3、360:-9、390:-18、410:-30。',
 '- 曲線維持八點，沒有新增或刪除 AutomationPoint。',
 '- 已完成 aceconv 封裝、516 檔案 roundtrip、check-car 比較及獨立 FMOD decompile。',
 '- 未安裝，未進行遊戲內播放或 A/B 聽感測試。'
) | Set-Content (Join-Path $dst 'README.md') -Encoding UTF8
$report = @(
 '# Ferrari SF-25 Sound Edition V8.5 驗證報告','',
 ('日期：'+(Get-Date).ToString('yyyy-MM-dd')+'（Asia/Taipei）'),
 '基底：V8.4 Preview、V8.4 專案及 V8.4 已解碼 FMOD Bank。',
 '修改範圍：僅 Transmission Event 的 Master volume AutomationCurve。','',
 '## Transmission Master Fade','',
 '- V8.4 原始曲線：70:-80、110:-20、150:0、300:0、330:-3、360:-9、390:-18、410:-30 dB。',
 ('- V8.4 在 position 190 的插值音量為 '+(Format-Number $level190)+' dB；V8.5 的 position 150 使用相同音量。'),
 '- V8.5 曲線：0:-80、70:-20、150:0、300:0、330:-3、360:-9、390:-18、410:-30 dB。',
 '- 曲線維持八點，只移動兩個既有點，沒有新增或刪除 AutomationPoint。',
 '- 獨立反編譯後逐點核對；Transmission 其他編譯物件保持相同。','',
 '## 保留內容','',
 ('- Source metadata 僅 '+$txMeta+' 一份改變；Compiled metadata 也只有同一份 Event XML 改變。'),
 ('- Source assets '+$baseAssetMap.Count+' 個檔案雜湊相同；解碼 PCM '+$oldPcm.Count+' 個檔案雜湊全部相同。'),
 '- EXT、INT、Gearbox 與 drivetrain_speed ParameterPreset 保留。',
 '- master_bank.strings.bank SHA-256 與 V8.4 相同。','',
 '## 建置與封裝驗證','',
 ('- aceconv fmodbank exit：'+$fmodExit+'；Preview pack exit：'+$packExit+'。'),
 ('- check-car V8.4/V8.5 exit：'+$check84Exit+'/'+$check85Exit+'；診斷差異 '+$diagDiff.Count+'；V8.5 '+$errors85+' errors / '+$warnings85+' warnings。'),
 ('- aceconv roundtrip：'+$roundMap.Count+' 個檔案，missing 0、extra 0、SHA-256 mismatch 0。'),
 ('- 獨立 Bank-only pack/decompile exit：'+$bankPackExit+'/'+$decompileExit+'；Master 曲線八點通過。'),
 ('- Preview：'+$preview),('- Package：'+$packageBytes+' bytes；SHA-256：'+$packageHash),
 ('- master_bank.bank SHA-256：'+$bankHash),'',
 '## 尚待執行期驗證','',
 '- 尚未取得 SF-25 Profiler／Live Update capture；drivetrain_speed 執行期映射仍未確認。',
 '- 尚未進行遊戲內 A/B 聽感測試。',
 '- 本次未安裝、未執行遊戲內播放測試。'
)
$report | Set-Content (Join-Path $dst 'V8.5_verified_report_zh-TW.md') -Encoding UTF8
$gate = @(
 '# V8.5 Gate 表','',
 '| 項目 | 驗收條件 | 結果 | 判定 |','|---|---|---|---|',
 ('| 基底 | V8.4 Preview SHA-256 相符 | '+$srcPkgHash+' | PASS |'),
 ('| Master 起始區 | 0:-80、70:-20、150:'+(Format-Number $level190)+' | Source XML/decompile 相同 | PASS |'),
 '| 190 參考值 | position 150 等於 V8.4 position 190 插值 | 0 dB | PASS |',
 '| 高端淡出 | 300:0、330:-3、360:-9、390:-18、410:-30 | 完整保留 | PASS |',
 '| 曲線結構 | 八點；新增／刪除點數皆為 0 | PASS | PASS |',
 '| Transmission 其他物件 | V8.4 compiled metadata 相同 | 0 unexpected differences | PASS |',
 '| Source / compiled metadata | 僅 Transmission Event XML 改變 | 1 file each | PASS |',
 ('| Assets / PCM | '+$baseAssetMap.Count+' assets；decoded PCM 無差異 | IDENTICAL | PASS |'),
 '| strings.bank / Preset | 與 V8.4 相同 | IDENTICAL | PASS |',
 ('| check-car | V8.4/V8.5 診斷集合一致 | '+$diagDiff.Count+' differences | PASS |'),
 ('| Roundtrip | 516 files、missing 0、extra 0、hash mismatch 0 | '+$roundMap.Count+'/0/0/0 | PASS |'),
 ('| Decompile | Bank-only pack/decompile exit '+$bankPackExit+'/'+$decompileExit+' | Master fade verified | PASS |'),
 '| 安裝 | 不安裝 | false | PASS |',
 '| Runtime 聽感 | 尚未執行遊戲內測試 | 待驗證 | PENDING |'
)
$gate | Set-Content (Join-Path $dst 'V8.5_gate_table_zh-TW.md') -Encoding UTF8
@(
 'Ferrari SF-25 Sound Edition V8.5 Preview',
 ('Base V8.4 SHA256: '+$srcPkgHash),
 ('Package: '+$preview),('Bytes: '+$packageBytes),('SHA256: '+$packageHash),('Bank SHA256: '+$bankHash),
 ('Master fade: '+$pointsText+'.'),
 ('Position 190 reference level: '+(Format-Number $level190)+' dB; position 150 matches.'),
 ('Source metadata changes: '+$metadataChanged.Count+' (Transmission Event only)'),
 ('Compiled metadata changes: '+$compiledDiff.Count+' (Transmission Event only)'),
 ('Decoded PCM: '+$oldPcm.Count+' files; SHA-256 mismatches=0'),
 ('check-car: '+$check84Exit+'/'+$check85Exit+'; diagnostic_diff='+$diagDiff.Count),
 ('Roundtrip: '+$roundMap.Count+'; missing=0; extra=0; sha_mismatch=0'),
 ('Bank-only pack/decompile: '+$bankPackExit+'/'+$decompileExit),
 'Installed=false','Runtime auditioned=false'
) | Set-Content (Join-Path $dst 'build_log.txt') -Encoding UTF8

Write-Output 'V8.5 BUILD PASS'
Write-Output "CURVE=$pointsText"
Write-Output "CHECK_CAR=$check84Exit/$check85Exit ERRORS=$errors85 WARNINGS=$warnings85 DIFF=$($diagDiff.Count)"
Write-Output "ROUNDTRIP=$($roundMap.Count)/516 MISSING=0 EXTRA=0 HASH_MISMATCH=0"
Write-Output "DECOMPILE=PASS PCM=$($oldPcm.Count)/0 NONPOINT_OBJECTS=$($baseNonPointIds.Count)"
Write-Output "PACKAGE=$preview BYTES=$packageBytes SHA256=$packageHash"
Write-Output "BANK_SHA256=$bankHash"
Write-Output 'INSTALLED=FALSE'
