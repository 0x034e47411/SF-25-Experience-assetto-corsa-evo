$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) { $PSNativeCommandUseErrorActionPreference = $false }

$work = Join-Path (Get-Location).Path 'work'
$src = Join-Path $work 'sf25_audiofix_v8_2_project'
$srcPkg = Join-Path $work 'SF25_Experience_audiofix_v8_2_preview.kspkg'
$srcRound = Join-Path $work 'sf25_audiofix_v8_2_roundtrip'
$srcDec = Join-Path $work 'v8_2_bank_decompiled'
$dst = Join-Path $work 'sf25_audiofix_v8_3_project'
$preview = Join-Path $work 'SF25_Experience_audiofix_v8_3_preview.kspkg'
$fmod = Join-Path $work 'sf25_audiofix_v8_3_fmodbank'
$round = Join-Path $work 'sf25_audiofix_v8_3_roundtrip'
$stage = Join-Path $work 'v8_3_bank_stage'
$bankPkg = Join-Path $work 'v8_3_bank_only.kspkg'
$dec = Join-Path $work 'v8_3_bank_decompiled'
$archive = 'D:\SF-25 Experience\versions\V8.3'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$tx = 'metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$txMeta = 'Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$preset = 'metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
$masterCurveId = '{e3cc5229-fa80-4ed6-8274-eae8f1d118a2}'
$masterId = '{aca3a575-47e8-4a95-916e-775fdcb19fe0}'
$speedId = '{16d083f2-76f7-4605-b2eb-52bdd8f44b31}'
$fade = @(
    [pscustomobject]@{x=300.0;y=0.0},
    [pscustomobject]@{x=330.0;y=-3.0},
    [pscustomobject]@{x=360.0;y=-9.0},
    [pscustomobject]@{x=390.0;y=-18.0},
    [pscustomobject]@{x=410.0;y=-30.0}
)

function Need([bool]$ok,[string]$message) { if (-not $ok) { throw $message } }
function Get-Hash256([string]$path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant() }
function Map([string]$root) {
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
function Rel($obj,[string]$name) {
    $node = $obj.SelectSingleNode("relationship[@name='$name']")
    if ($null -eq $node) { return ,@() }
    $ids = @()
    foreach ($entry in $node.SelectNodes('destination')) { $ids += $entry.InnerText.Trim() }
    return ,$ids
}
function Num([string]$value) { [double]::Parse($value,[Globalization.CultureInfo]::InvariantCulture) }
# aceconv normalizes FMOD float text during bank compilation/decompilation.
# Compare serialized values within explicit absolute tolerances.
function Near([string]$left,[string]$right,[double]$tolerance) { return ([Math]::Abs((Num $left) - (Num $right)) -le $tolerance) }
function Fmt([double]$value) { $value.ToString('R',[Globalization.CultureInfo]::InvariantCulture) }
function SpeedCurves($doc) {
    $ids = @()
    foreach ($curve in $doc.SelectNodes('/objects/object[@class="AutomationCurve"]')) {
        $param = $curve.SelectSingleNode("relationship[@name='parameter']/destination")
        if ($null -ne $param -and $param.InnerText.Trim() -eq $speedId) { $ids += $curve.GetAttribute('id') }
    }
    return ,$ids
}
function Owners($doc) {
    $result = @{}
    foreach ($automator in $doc.SelectNodes('/objects/object[@class="Automator"]')) {
        $property = Val $automator 'nameOfPropertyBeingAutomated'
        foreach ($id in (Rel $automator 'automationCurves')) { $result[$id] = $property }
    }
    return ,$result
}
function Points($objMap,$curve) {
    $result = @()
    foreach ($id in (Rel $curve 'automationPoints')) {
        Need ($objMap.ContainsKey($id)) "Missing AutomationPoint $id"
        $point = $objMap[$id]
        $result += [pscustomobject]@{id=$id;x=(Num (Val $point 'position'));y=(Num (Val $point 'value'))}
    }
    return ,$result
}
function NewProperty($doc,[string]$name,[string]$value) {
    $prop = $doc.CreateElement('property')
    $prop.SetAttribute('name',$name)
    $valNode = $doc.CreateElement('value')
    $valNode.InnerText = $value
    [void]$prop.AppendChild($valNode)
    return $prop
}
function CompareMap($before,$after,[string]$label) {
    $missing = @($before.Keys | Where-Object { -not $after.ContainsKey($_) })
    $extra = @($after.Keys | Where-Object { -not $before.ContainsKey($_) })
    $diff = @($before.Keys | Where-Object { $after.ContainsKey($_) -and $before[$_] -ne $after[$_] })
    Need ($missing.Count -eq 0 -and $extra.Count -eq 0 -and $diff.Count -eq 0) "$label mismatch: missing=$($missing.Count), extra=$($extra.Count), changed=$($diff.Count)"
}

Write-Output 'V8.3 PREFLIGHT'
foreach ($path in @($src,$srcPkg,$srcRound,$srcDec,(Join-Path $src 'V8.2_manifest.json'),$ace)) {
    Need (Test-Path -LiteralPath $path) "Required source missing: $path"
}
foreach ($path in @($dst,$preview,$fmod,$round,$stage,$bankPkg,$dec,$archive)) {
    Need (-not (Test-Path -LiteralPath $path)) "Output exists; refusing overwrite: $path"
}
$srcManifest = Get-Content (Join-Path $src 'V8.2_manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$srcPkgHash = Get-Hash256 $srcPkg
Need ($srcManifest.version -eq 'V8.2' -and $srcManifest.package.sha256 -eq $srcPkgHash) 'V8.2 manifest/package hash mismatch.'
$srcPayload = Join-Path $src '_package_payload'
$srcAssets = Join-Path $src 'assets'
$srcMetadata = Join-Path $src 'metadata'
$srcPayloadMap = Map $srcPayload
$srcAssetMap = Map $srcAssets
$srcMetadataMap = Map $srcMetadata
$srcRoundMap = Map $srcRound
Need ($srcPayloadMap.Count -eq 516 -and $srcRoundMap.Count -eq 516) 'V8.2 payload/roundtrip should contain 516 files.'
CompareMap $srcPayloadMap $srcRoundMap 'V8.2 payload vs roundtrip'
Write-Output "V8_2_INPUT=PASS SHA256=$srcPkgHash PAYLOAD=$($srcPayloadMap.Count) ASSETS=$($srcAssetMap.Count)"

Write-Output 'CLONE V8.2 PROJECT'
New-Item -ItemType Directory -Path $dst | Out-Null
foreach ($folder in @('assets','metadata','_bank','_package_payload')) {
    Copy-Item -LiteralPath (Join-Path $src $folder) -Destination $dst -Recurse
}
Copy-Item -LiteralPath (Join-Path $src 'master_bank.fspro') -Destination $dst

Write-Output 'READ AND VALIDATE TRANSMISSION SOURCE'
$srcTxPath = Join-Path $src $tx
$dstTxPath = Join-Path $dst $tx
$srcTx = Xml $srcTxPath
$srcObj = Objects $srcTx
$curveIds = SpeedCurves $srcTx
$owners = Owners $srcTx
Need ($curveIds.Count -eq 312 -and $curveIds -contains $masterCurveId) 'Expected 312 drivetrain_speed curves including Master gate.'
$volCount = @($curveIds | Where-Object { $owners[$_] -eq 'volume' }).Count
$pitchCount = @($curveIds | Where-Object { $owners[$_] -eq 'pitch' }).Count
Need ($volCount -eq 162 -and $pitchCount -eq 150) "Unexpected curve owners: volume=$volCount pitch=$pitchCount."
$shiftIds = @($curveIds | Where-Object { $_ -ne $masterCurveId })
$shiftVol = @($shiftIds | Where-Object { $owners[$_] -eq 'volume' }).Count
$shiftPitch = @($shiftIds | Where-Object { $owners[$_] -eq 'pitch' }).Count
Need ($shiftIds.Count -eq 311 -and $shiftVol -eq 161 -and $shiftPitch -eq 150) 'Expected 311 base curves: 161 volume + 150 pitch.'
$masterCurve = $srcObj[$masterCurveId]
$masterPts = Points $srcObj $masterCurve
Need ($masterPts.Count -eq 2 -and $masterPts[0].x -eq 110 -and $masterPts[0].y -eq -80 -and $masterPts[1].x -eq 125 -and $masterPts[1].y -eq 0) 'V8.2 Master gate points differ from 110:-80,125:0.'
$master = $srcObj[$masterId]
Need ($null -ne $master) 'EventMixerMaster is missing.'
$masterOwnsGate = $false
foreach ($automatorId in (Rel $master 'automators')) {
    Need ($srcObj.ContainsKey($automatorId)) "Master automator missing: $automatorId"
    $a = $srcObj[$automatorId]
    if ((Val $a 'nameOfPropertyBeingAutomated') -eq 'volume' -and ((Rel $a 'automationCurves') -contains $masterCurveId)) { $masterOwnsGate = $true }
}
Need $masterOwnsGate 'Low speed gate is not attached to Master volume.'
$sounds = @($srcTx.SelectNodes('/objects/object[@class="SingleSound"]'))
Need ($sounds.Count -eq 156) "Expected 156 SingleSound objects; found $($sounds.Count)."
$sourceMaxEnd = 0.0
$soundRows = @()
foreach ($sound in $sounds) {
    $startValue = Num (Val $sound 'start')
    $lengthValue = Num (Val $sound 'length')
    $endValue = $startValue + $lengthValue
    if ($endValue -gt $sourceMaxEnd) { $sourceMaxEnd = $endValue }
    $soundRows += [pscustomobject]@{
        instrument_id=$sound.GetAttribute('id')
        original_start=(Fmt $startValue)
        new_start=(Fmt ($startValue + 60))
        length=(Val $sound 'length')
        original_end=(Fmt $endValue)
        new_end=(Fmt ($endValue + 60))
    }
}
Need ([Math]::Abs($sourceMaxEnd - 350) -lt 0.00001) "V8.2 longest instrument end is $sourceMaxEnd, expected 350."
$srcPreset = Xml (Join-Path $src $preset)
$srcPresetObj = Objects $srcPreset
Need $srcPresetObj.ContainsKey($speedId) 'drivetrain_speed preset missing.'
Need ((Val $srcPresetObj[$speedId] 'minimum') -eq '110' -and (Val $srcPresetObj[$speedId] 'maximum') -eq '410' -and (Val $srcPresetObj[$speedId] 'initialValue') -eq '150') 'V8.2 speed range/initial mismatch.'
Write-Output "BASELINE=PASS CURVES=$($curveIds.Count) SHIFTED=$($shiftIds.Count) VOLUME=$shiftVol PITCH=$shiftPitch POINTS=TO_BE_COUNTED SOUNDS=$($sounds.Count) MAX_END=$sourceMaxEnd"

Write-Output 'APPLY +60 TO 311 BASE CURVES AND 156 INSTRUMENT STARTS'
$dstTx = Xml $dstTxPath
$dstObj = Objects $dstTx
$shiftPointCount = 0
$curveMapRows = @()
$minNewX = [double]::PositiveInfinity
$maxNewX = [double]::NegativeInfinity
foreach ($id in $shiftIds) {
    Need ($dstObj.ContainsKey($id)) "Target curve missing: $id"
    $curve = $dstObj[$id]
    $pointIds = Rel $curve 'automationPoints'
    Need ($pointIds.Count -gt 0) "Curve has no AutomationPoints: $id"
    $curveMin = [double]::PositiveInfinity
    $curveMax = [double]::NegativeInfinity
    foreach ($pointId in $pointIds) {
        Need ($dstObj.ContainsKey($pointId)) "Curve point missing: $pointId"
        $point = $dstObj[$pointId]
        $newX = (Num (Val $point 'position')) + 60
        SetVal $point 'position' (Fmt $newX)
        if ($newX -lt $curveMin) { $curveMin = $newX }
        if ($newX -gt $curveMax) { $curveMax = $newX }
        if ($newX -lt $minNewX) { $minNewX = $newX }
        if ($newX -gt $maxNewX) { $maxNewX = $newX }
        $shiftPointCount++
    }
    $curveMapRows += [pscustomobject]@{curve_id=$id;property=$owners[$id];points=$pointIds.Count;x_offset=60;new_min_x=(Fmt $curveMin);new_max_x=(Fmt $curveMax)}
}
foreach ($sound in $dstTx.SelectNodes('/objects/object[@class="SingleSound"]')) {
    $oldStart = Num (Val $sound 'start')
    SetVal $sound 'start' (Fmt ($oldStart + 60))
}
$masterDstCurve = $dstObj[$masterCurveId]
$masterRel = $masterDstCurve.SelectSingleNode("relationship[@name='automationPoints']")
Need ($null -ne $masterRel) 'Master automationPoints relationship missing.'
foreach ($fadePoint in $fade) {
    $newId = '{' + [guid]::NewGuid().ToString() + '}'
    Need (-not $dstObj.ContainsKey($newId)) 'Generated duplicate AutomationPoint GUID.'
    $pointNode = $dstTx.CreateElement('object')
    $pointNode.SetAttribute('class','AutomationPoint')
    $pointNode.SetAttribute('id',$newId)
    [void]$pointNode.AppendChild((NewProperty $dstTx 'position' (Fmt $fadePoint.x)))
    [void]$pointNode.AppendChild((NewProperty $dstTx 'value' (Fmt $fadePoint.y)))
    [void]$dstTx.SelectSingleNode('/objects').AppendChild($pointNode)
    $dest = $dstTx.CreateElement('destination')
    $dest.InnerText = $newId
    [void]$masterRel.AppendChild($dest)
}
SaveXml $dstTx $dstTxPath

Write-Output 'VERIFY SOURCE XML CHANGES'
$editTx = Xml $dstTxPath
$editObj = Objects $editTx
$editCurveIds = SpeedCurves $editTx
Need ($editCurveIds.Count -eq 312) 'V8.3 speed curve count changed.'
$verifiedPoints = 0
foreach ($id in $shiftIds) {
    $oldIds = Rel $srcObj[$id] 'automationPoints'
    $newIds = Rel $editObj[$id] 'automationPoints'
    Need ($oldIds.Count -eq $newIds.Count) "Point count changed: $id"
    for ($i=0; $i -lt $oldIds.Count; $i++) {
        Need ($oldIds[$i] -eq $newIds[$i]) "Point GUID/order changed: $id index $i"
        $oldPoint = $srcObj[$oldIds[$i]]
        $newPoint = $editObj[$newIds[$i]]
        Need ((Num (Val $newPoint 'position')) -eq ((Num (Val $oldPoint 'position')) + 60)) "X+60 mismatch: $id index $i"
        Need ((Val $oldPoint 'value') -eq (Val $newPoint 'value')) "Y changed: $id index $i"
        $verifiedPoints++
    }
}
Need ($verifiedPoints -eq $shiftPointCount) 'AutomationPoint verification count mismatch.'
$sourceSoundMap = @{}
foreach ($sound in $srcTx.SelectNodes('/objects/object[@class="SingleSound"]')) { $sourceSoundMap[$sound.GetAttribute('id')] = $sound }
$verifiedSounds = 0
foreach ($sound in $editTx.SelectNodes('/objects/object[@class="SingleSound"]')) {
    $id = $sound.GetAttribute('id')
    Need $sourceSoundMap.ContainsKey($id) "Unexpected SingleSound GUID: $id"
    Need ((Num (Val $sound 'start')) -eq ((Num (Val $sourceSoundMap[$id] 'start')) + 60)) "SingleSound start shift mismatch: $id"
    Need ((Val $sound 'length') -eq (Val $sourceSoundMap[$id] 'length')) "SingleSound length changed: $id"
    $verifiedSounds++
}
Need ($verifiedSounds -eq 156) 'SingleSound verification count mismatch.'
$editObj = Objects $editTx
$editMasterPts = Points $editObj $editObj[$masterCurveId]
Need ($editMasterPts.Count -eq 7) "Master volume curve should have seven points; found $($editMasterPts.Count)."
Need ($editMasterPts[0].x -eq 110 -and $editMasterPts[0].y -eq -80 -and $editMasterPts[1].x -eq 125 -and $editMasterPts[1].y -eq 0) 'Master low speed gate changed.'
for ($i=0; $i -lt 5; $i++) {
    Need ($editMasterPts[$i+2].x -eq $fade[$i].x -and $editMasterPts[$i+2].y -eq $fade[$i].y) "Master fade point mismatch at $i."
}
$editPreset = Xml (Join-Path $dst $preset)
$editPresetObj = Objects $editPreset
Need ((Val $editPresetObj[$speedId] 'minimum') -eq '110' -and (Val $editPresetObj[$speedId] 'maximum') -eq '410' -and (Val $editPresetObj[$speedId] 'initialValue') -eq '150') 'Speed ParameterPreset was modified.'
$curveMapRows | Export-Csv (Join-Path $dst 'transmission_curve_mapping.csv') -NoTypeInformation -Encoding UTF8
$soundRows | Export-Csv (Join-Path $dst 'single_sound_mapping.csv') -NoTypeInformation -Encoding UTF8
$dstAssetMap = Map (Join-Path $dst 'assets')
CompareMap $srcAssetMap $dstAssetMap 'Source assets'
$dstMetaMap = Map (Join-Path $dst 'metadata')
$metaChanged = @($srcMetadataMap.Keys | Where-Object { $dstMetaMap.ContainsKey($_) -and $srcMetadataMap[$_] -ne $dstMetaMap[$_] })
$metaMissing = @($srcMetadataMap.Keys | Where-Object { -not $dstMetaMap.ContainsKey($_) })
$metaExtra = @($dstMetaMap.Keys | Where-Object { -not $srcMetadataMap.ContainsKey($_) })
Need ($metaMissing.Count -eq 0 -and $metaExtra.Count -eq 0 -and $metaChanged.Count -eq 1 -and $metaChanged[0] -eq $txMeta) "Unexpected V8.3 metadata changes."
CompareMap $srcPayloadMap (Map (Join-Path $dst '_package_payload')) 'Pre-build package payload'
Write-Output "SOURCE_EDIT=PASS SHIFTED_CURVES=$($shiftIds.Count) SHIFTED_POINTS=$shiftPointCount SOUNDS=$verifiedSounds MASTER_FADE=5 ASSETS=IDENTICAL"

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
Copy-Item $builtBank.FullName (Join-Path $dst '_bank\master_bank_template.bank') -Force
Copy-Item $builtBank.FullName $payloadBank -Force
$stringsHash = Get-Hash256 $payloadStrings
Need ($stringsHash -eq $srcPayloadMap['content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank']) 'strings.bank hash changed.'
$payloadMap = Map $payload
$payloadChanged = @($srcPayloadMap.Keys | Where-Object { $payloadMap.ContainsKey($_) -and $srcPayloadMap[$_] -ne $payloadMap[$_] })
$payloadMissing = @($srcPayloadMap.Keys | Where-Object { -not $payloadMap.ContainsKey($_) })
$payloadExtra = @($payloadMap.Keys | Where-Object { -not $srcPayloadMap.ContainsKey($_) })
Need ($payloadMap.Count -eq 516 -and $payloadMissing.Count -eq 0 -and $payloadExtra.Count -eq 0 -and $payloadChanged.Count -eq 1 -and $payloadChanged[0] -eq 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank') 'Unexpected payload changes after bank build.'
$payloadRows = @()
foreach ($file in Get-ChildItem $payload -File -Recurse | Sort-Object FullName) {
    $relative = $file.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\')
    $payloadRows += [pscustomobject]@{file=$relative;bytes=$file.Length;sha256=(Get-Hash256 $file.FullName)}
}
$payloadRows | Export-Csv (Join-Path $dst 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8

Write-Output 'PACK V8.3 PREVIEW'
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
Need ($packExit -eq 0 -and (Test-Path $preview)) "aceconv pack exit code $packExit."
$packageHash = Get-Hash256 $preview
$packageBytes = (Get-Item $preview).Length

Write-Output 'CHECK-CAR BASELINE COMPARISON'
& $ace check-car $srcPkg *> (Join-Path $dst 'check-car_v8_2.txt')
$check82Exit = $LASTEXITCODE
& $ace check-car $preview *> (Join-Path $dst 'check-car_v8_3.txt')
$check83Exit = $LASTEXITCODE
$diag82 = @(Get-Content (Join-Path $dst 'check-car_v8_2.txt') | Where-Object { $_ -match '^\s*(ERROR|warn)\b' } | ForEach-Object { $_.Trim() } | Sort-Object)
$diag83 = @(Get-Content (Join-Path $dst 'check-car_v8_3.txt') | Where-Object { $_ -match '^\s*(ERROR|warn)\b' } | ForEach-Object { $_.Trim() } | Sort-Object)
$diagDiff = @(Compare-Object $diag82 $diag83 -CaseSensitive)
if ($diagDiff.Count -eq 0) { 'No diagnostic differences from V8.2.' | Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8 }
else { $diagDiff | Format-Table | Out-String | Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8 }
Need ($check82Exit -eq $check83Exit -and $diagDiff.Count -eq 0) "check-car differs: exit=$check82Exit/$check83Exit diff=$($diagDiff.Count)."
$errors83 = @($diag83 | Where-Object { $_ -match '^ERROR\b' }).Count
$warnings83 = @($diag83 | Where-Object { $_ -match '^warn\b' }).Count
Write-Output "CHECK_CAR=PASS EXIT=$check82Exit/$check83Exit ERRORS=$errors83 WARNINGS=$warnings83 DIFF=$($diagDiff.Count)"

Write-Output 'FULL ACECONV PACKAGE ROUNDTRIP HASH CHECK'
& $ace unpack $preview $round *> (Join-Path $dst 'unpack.log')
$unpackExit = $LASTEXITCODE
Need ($unpackExit -eq 0 -and (Test-Path $round)) "aceconv unpack exit code $unpackExit."
$roundMap = Map $round
$missing = @($payloadMap.Keys | Where-Object { -not $roundMap.ContainsKey($_) })
$extra = @($roundMap.Keys | Where-Object { -not $payloadMap.ContainsKey($_) })
$mismatch = @($payloadMap.Keys | Where-Object { $roundMap.ContainsKey($_) -and $payloadMap[$_] -ne $roundMap[$_] })
Need ($roundMap.Count -eq 516 -and $missing.Count -eq 0 -and $extra.Count -eq 0 -and $mismatch.Count -eq 0) "Roundtrip failed: files=$($roundMap.Count) missing=$($missing.Count) extra=$($extra.Count) mismatch=$($mismatch.Count)."
$roundRows = @()
foreach ($key in ($roundMap.Keys | Sort-Object)) { $roundRows += [pscustomobject]@{file=$key;payload_sha256=$payloadMap[$key];unpacked_sha256=$roundMap[$key];result='IDENTICAL'} }
$roundRows | Export-Csv (Join-Path $dst 'roundtrip_file_hashes.csv') -NoTypeInformation -Encoding UTF8
[ordered]@{result='PASS';package=$preview;package_sha256=$packageHash;files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;aceconv_vorbis='0.8'} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $dst 'roundtrip_report.json') -Encoding UTF8
Write-Output "ROUNDTRIP=PASS FILES=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"

Write-Output 'INDEPENDENT BANK-ONLY PACK / DECOMPILE'
New-Item -ItemType Directory -Path (Join-Path $stage 'content\sfx') -Force | Out-Null
Copy-Item $payloadBank (Join-Path $stage 'content\sfx\master_bank.bank')
Copy-Item $payloadStrings (Join-Path $stage 'content\sfx\master_bank.strings.bank')
& $ace pack $stage $bankPkg *> (Join-Path $dst 'bank_only_pack.log')
$bankPackExit = $LASTEXITCODE
Need ($bankPackExit -eq 0 -and (Test-Path $bankPkg)) "Bank-only pack exit code $bankPackExit."
& $ace fmod-decompile $bankPkg 'master_bank' $dec *> (Join-Path $dst 'bank_decompile.log')
$decompileExit = $LASTEXITCODE
Need ($decompileExit -eq 0 -and (Test-Path $dec)) "FMOD decompile exit code $decompileExit."

Write-Output 'VERIFY COMPILED BANK'
$compiledTxPath = Join-Path $dec $tx
$compiledPresetPath = Join-Path $dec $preset
Need (Test-Path $compiledTxPath) 'Compiled Transmission XML missing.'
Need (Test-Path $compiledPresetPath) 'Compiled speed preset missing.'
$compiledTx = Xml $compiledTxPath
$compiledObj = Objects $compiledTx
Need ((SpeedCurves $compiledTx).Count -eq 312) 'Compiled speed curve count mismatch.'
foreach ($id in $shiftIds) {
    $compiledCurve = $compiledObj[$id]
    Need ($null -ne $compiledCurve) "Compiled curve missing: $id"
    $editedCurve = $editObj[$id]
    $editedIds = Rel $editedCurve 'automationPoints'
    $compiledIds = Rel $compiledCurve 'automationPoints'
    Need ($editedIds.Count -eq $compiledIds.Count) "Compiled point count mismatch: $id"
    for ($i=0; $i -lt $editedIds.Count; $i++) {
        Need ($editedIds[$i] -eq $compiledIds[$i]) "Compiled point GUID/order mismatch: $id/$i"
        Need (Near (Val $editObj[$editedIds[$i]] 'position') (Val $compiledObj[$compiledIds[$i]] 'position') 0.000000001) "Compiled X mismatch: $id/$i"
        Need ((Val $editObj[$editedIds[$i]] 'value') -eq (Val $compiledObj[$compiledIds[$i]] 'value')) "Compiled Y mismatch: $id/$i"
    }
}
$compiledSounds = @($compiledTx.SelectNodes('/objects/object[@class="SingleSound"]'))
Need ($compiledSounds.Count -eq 156) 'Compiled SingleSound count mismatch.'
foreach ($sound in $compiledSounds) {
    $id = $sound.GetAttribute('id')
    Need ($sourceSoundMap.ContainsKey($id)) "Compiled unexpected SingleSound: $id"
    Need (Near (Val $sound 'start') (Val $editObj[$id] 'start') 0.00002) "Compiled SingleSound start mismatch: $id"
    Need (Near (Val $sound 'length') (Val $editObj[$id] 'length') 0.00002) "Compiled SingleSound length mismatch: $id"
}
$compiledObj = Objects $compiledTx
$compiledMasterPts = Points $compiledObj $compiledObj[$masterCurveId]
Need ($compiledMasterPts.Count -eq 7) 'Compiled Master curve point count mismatch.'
Need ($compiledMasterPts[0].x -eq 110 -and $compiledMasterPts[0].y -eq -80 -and $compiledMasterPts[1].x -eq 125 -and $compiledMasterPts[1].y -eq 0) 'Compiled low speed gate changed.'
for ($i=0; $i -lt 5; $i++) { Need ($compiledMasterPts[$i+2].x -eq $fade[$i].x -and $compiledMasterPts[$i+2].y -eq $fade[$i].y) "Compiled high speed fade mismatch at $i." }
$compiledPreset = Objects (Xml $compiledPresetPath)
Need ((Val $compiledPreset[$speedId] 'minimum') -eq '110' -and (Val $compiledPreset[$speedId] 'maximum') -eq '410' -and (Val $compiledPreset[$speedId] 'initialValue') -eq '150') 'Compiled speed range or initial value changed.'

$oldMeta = Map (Join-Path $srcDec 'metadata')
$newMeta = Map (Join-Path $dec 'metadata')
$metaDiff = @($oldMeta.Keys | Where-Object { $newMeta.ContainsKey($_) -and $oldMeta[$_] -ne $newMeta[$_] })
$metaMissing2 = @($oldMeta.Keys | Where-Object { -not $newMeta.ContainsKey($_) })
$metaExtra2 = @($newMeta.Keys | Where-Object { -not $oldMeta.ContainsKey($_) })
Need ($metaDiff.Count -eq 1 -and $metaDiff[0] -eq $txMeta -and $metaMissing2.Count -eq 0 -and $metaExtra2.Count -eq 0) "Unexpected compiled metadata changes: $($metaDiff -join ', ')."
$oldPcm = Map (Join-Path $srcDec 'assets\master_bank')
$newPcm = Map (Join-Path $dec 'assets\master_bank')
CompareMap $oldPcm $newPcm 'Decoded PCM V8.2 vs V8.3'
$extRelative = 'metadata\Event\{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml'
$intRelative = 'metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
Need ((Get-Hash256 (Join-Path $srcDec $extRelative)) -eq (Get-Hash256 (Join-Path $dec $extRelative))) 'Compiled EXT metadata changed.'
Need ((Get-Hash256 (Join-Path $srcDec $intRelative)) -eq (Get-Hash256 (Join-Path $dec $intRelative))) 'Compiled INT metadata changed.'
$metaRows = @()
foreach ($key in ($oldMeta.Keys | Sort-Object)) {
    $metaRows += [pscustomobject]@{file=$key;v8_2_sha256=$oldMeta[$key];v8_3_sha256=$newMeta[$key];result=$(if ($oldMeta[$key] -eq $newMeta[$key]) {'IDENTICAL'} else {'EXPECTED_TX_CHANGE'})}
}
$metaRows | Export-Csv (Join-Path $dst 'compiled_metadata_diff.csv') -NoTypeInformation -Encoding UTF8
Write-Output "COMPILED_BANK=PASS METADATA_DIFF=1 PCM=$($oldPcm.Count)/0 EXT_INT=IDENTICAL"

Write-Output 'WRITE REPORTS AND MANIFEST'
$bankHash = Get-Hash256 $payloadBank
$manifest = [ordered]@{
    version='V8.3'
    base_version='V8.2'
    built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
    source_preview_sha256=$srcPkgHash
    build_tool=$ace
    aceconv_bank_vorbis='0.8'
    changes=[ordered]@{
        only='Transmission Event XML'
        curve_mapping='311 non-Master drivetrain_speed curves: X_old + 60'
        instrument_mapping='156 SingleSound starts: start_old + 60; length unchanged'
        master_curve='110:-80,125:0 preserved; added 300:0,330:-3,360:-9,390:-18,410:-30 dB'
        parameter='drivetrain_speed 110..410, initial 150 preserved'
        rpms_proxy_added=$false
        gearbox_changed=$false
    }
    transmission=[ordered]@{
        curves_total=312
        shifted_curves=$shiftIds.Count
        shifted_volume_curves=$shiftVol
        shifted_pitch_curves=$shiftPitch
        shifted_points=$shiftPointCount
        shifted_point_x_min=$minNewX
        shifted_point_x_max=$maxNewX
        single_sounds=$verifiedSounds
        master_curve_points=7
        runtime_units_verified=$false
        rpm_runtime_verified=$false
    }
    preserved=[ordered]@{
        source_assets=$srcAssetMap.Count
        decoded_pcm_files=$oldPcm.Count
        decoded_pcm_hash_mismatches=0
        gearbox_compiled_metadata_unchanged=$true
        engine_ext_compiled_unchanged=$true
        engine_int_compiled_unchanged=$true
        strings_bank_sha256=$stringsHash
    }
    check_car=[ordered]@{
        v8_2_exit=$check82Exit
        v8_3_exit=$check83Exit
        v8_3_errors=$errors83
        v8_3_warnings=$warnings83
        diagnostic_differences=$diagDiff.Count
        result='PASS'
    }
    roundtrip=[ordered]@{files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;result='PASS'}
    package=[ordered]@{path=$preview;bytes=$packageBytes;sha256=$packageHash;bank_sha256=$bankHash}
    pid_fix=[ordered]@{reserved_auto_variable_avoided='$PID';native_exit_code_variable='$LASTEXITCODE'}
    installed=$false
    runtime_auditioned=$false
}
$manifest | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $dst 'V8.3_manifest.json') -Encoding UTF8
$report = @(
    '# Ferrari SF-25 Sound Edition V8.3 驗證報告',
    '',
    ('日期：' + (Get-Date).ToString('yyyy-MM-dd') + '（Asia/Taipei）'),
    '基底：V8.2 Preview 與已驗證 V8.2 專案。',
    '修改範圍：僅 Transmission Event metadata；Gearbox、EXT、INT、素材及 strings.bank 保持 V8.2。',
    '',
    '## Transmission',
    '',
    ('- 311 條非 Master drivetrain_speed 曲線逐點 X+60；包含 ' + $shiftVol + ' 條 volume 與 ' + $shiftPitch + ' 條 pitch；GUID、Y、點數及順序保留。'),
    ('- 已平移 AutomationPoint：' + $shiftPointCount + ' 個；新 X 範圍 ' + (Fmt $minNewX) + ' 至 ' + (Fmt $maxNewX) + '。'),
    ('- 156 個 SingleSound 的 start 全部 +60，length 未變；最長 Instrument 終點由 350 移至 410。'),
    '- Master 低速 gate 保留 110:-80 dB、125:0 dB。',
    '- Master 高值淡出：300:0、330:-3、360:-9、390:-18、410:-30 dB。',
    '- drivetrain_speed Preset 保留 110..410、initial 150；目前沒有 runtime capture 能證明物理單位。',
    '- 未新增 rpms Proxy；RPM 是否送至 Transmission EventInstance 仍待 Profiler／Live Update 確認。',
    '',
    '## 保留內容',
    '',
    '- Gearbox metadata 與 V8.2 編譯 Bank 相同，保持 V8.2 的 UNCONDITIONAL 結構。',
    '- EXT／INT 編譯 metadata SHA-256 相同；解碼 PCM ' + $oldPcm.Count + ' 個檔案雜湊完全一致。',
    '- Source assets ' + $srcAssetMap.Count + ' 個檔案雜湊一致；strings.bank 雜湊一致。',
    '',
    '## 建置與封裝驗證',
    '',
    ('- aceconv fmodbank exit：' + $fmodExit + '；Bank-only pack/decompile exit：' + $bankPackExit + '/' + $decompileExit + '。'),
    ('- check-car V8.2/V8.3 exit：' + $check82Exit + '/' + $check83Exit + '；診斷差異 ' + $diagDiff.Count + '；V8.3 ' + $errors83 + ' errors / ' + $warnings83 + ' warnings。'),
    ('- aceconv roundtrip：' + $roundMap.Count + ' 個檔案，missing 0、extra 0、SHA-256 mismatch 0。'),
    ('- Preview：' + $preview),
    ('- Package：' + $packageBytes + ' bytes；SHA-256：' + $packageHash),
    ('- master_bank.bank SHA-256：' + $bankHash),
    '',
    '## 尚待執行期驗證',
    '',
    '- 尚未取得目標 SF-25 Profiler／Live Update capture，drivetrain_speed 單位與 runtime 映射未確認。',
    '- 高值淡出是第一輪設計候選，尚未進行遊戲內 A/B 聽感測試。',
    '- 本次未安裝、未進行遊戲內播放測試。',
    '- PowerShell 未使用保留的 $PID 自動變數名稱；外部程式退出碼以 $LASTEXITCODE 取得。',
    '- 編譯後數值驗證：曲線 X 絕對容差 1e-9；SingleSound start/length 絕對容差 0.00002（先前觀察最大差值 0.0000152587890625）。'
)
$report | Set-Content (Join-Path $dst 'V8.3_verified_report_zh-TW.md') -Encoding UTF8
$gate = @(
    '# V8.3 Gate 表',
    '',
    '| 項目 | 驗收條件 | 結果 | 判定 |',
    '|---|---|---|---|',
    ('| 基底 | V8.2 Manifest / Preview SHA-256 相符 | ' + $srcPkgHash + ' | PASS |'),
    ('| 曲線 | 311 條逐點 X+60；Y/GUID/點數/順序保留 | ' + $shiftPointCount + ' points | PASS |'),
    ('| Instrument | 156 個 start +60、length 不變 | ' + $verifiedSounds + ' | PASS |'),
    '| 低速 gate | 110:-80、125:0 保留 | PASS | PASS |',
    '| 高值淡出 | 300/330/360/390/410 | 0/-3/-9/-18/-30 dB | PASS |',
    '| Preset | min 110、max 410、initial 150 | 未修改 | PASS |',
    '| Gearbox / EXT / INT | compiled metadata 與 PCM 保留 | IDENTICAL | PASS |',
    ('| check-car | V8.2/V8.3 診斷集合一致 | ' + $diagDiff.Count + ' differences | PASS |'),
    ('| Roundtrip | 516 files、missing 0、extra 0、hash mismatch 0 | ' + $roundMap.Count + '/0/0/0 | PASS |'),
    '| RPM runtime | Profiler 證實 EventInstance 收到 rpms | 待確認 | PENDING |',
    '| 聽感 | 300 以下一致、300..410 平順退場 | 尚未測試 | PENDING |',
    '| 安裝 | 不安裝 | false | PASS |'
)
$gate | Set-Content (Join-Path $dst 'V8.3_gate_table_zh-TW.md') -Encoding UTF8
@(
    'Ferrari SF-25 Sound Edition V8.3 Preview',
    ('Base V8.2 SHA256: ' + $srcPkgHash),
    ('Package: ' + $preview),
    ('Bytes: ' + $packageBytes),
    ('SHA256: ' + $packageHash),
    ('Bank SHA256: ' + $bankHash),
    ('Transmission curves shifted: ' + $shiftIds.Count + '; points=' + $shiftPointCount),
    ('SingleSound starts shifted: ' + $verifiedSounds),
    'Master low gate preserved; high fade 300:0,330:-3,360:-9,390:-18,410:-30.',
    ('check-car: ' + $check82Exit + '/' + $check83Exit + '; diagnostic_diff=' + $diagDiff.Count),
    ('Roundtrip: ' + $roundMap.Count + '; missing=0; extra=0; sha_mismatch=0'),
    'Installed=false',
    'Runtime auditioned=false',
    'PowerShell reserved $PID variable avoided; native exit status via $LASTEXITCODE.'
) | Set-Content (Join-Path $dst 'build_log.txt') -Encoding UTF8

Write-Output 'ARCHIVE V8.3'
New-Item -ItemType Directory -Path $archive | Out-Null
$archiveItems = @(
    @($preview,(Split-Path -Leaf $preview)),
    @($payloadBank,'master_bank.bank'),
    @($payloadStrings,'master_bank.strings.bank'),
    @((Join-Path $dst 'V8.3_manifest.json'),'V8.3_manifest.json'),
    @((Join-Path $dst 'V8.3_verified_report_zh-TW.md'),'V8.3_verified_report_zh-TW.md'),
    @((Join-Path $dst 'V8.3_gate_table_zh-TW.md'),'V8.3_gate_table_zh-TW.md'),
    @((Join-Path $dst 'build_log.txt'),'build_log.txt'),
    @($PSCommandPath,'build_sf25_audiofix_v8_3.ps1'),
    @((Join-Path $dst 'transmission_curve_mapping.csv'),'transmission_curve_mapping.csv'),
    @((Join-Path $dst 'single_sound_mapping.csv'),'single_sound_mapping.csv'),
    @((Join-Path $dst 'payload_file_hashes.csv'),'payload_file_hashes.csv'),
    @((Join-Path $dst 'roundtrip_file_hashes.csv'),'roundtrip_file_hashes.csv'),
    @((Join-Path $dst 'compiled_metadata_diff.csv'),'compiled_metadata_diff.csv'),
    @((Join-Path $dst 'roundtrip_report.json'),'roundtrip_report.json'),
    @((Join-Path $dst 'check-car_v8_2.txt'),'check-car_v8_2.txt'),
    @((Join-Path $dst 'check-car_v8_3.txt'),'check-car_v8_3.txt'),
    @((Join-Path $dst 'check-car_diff.txt'),'check-car_diff.txt'),
    @((Join-Path $dst 'fmodbank_build.log'),'fmodbank_build.log'),
    @((Join-Path $dst 'pack.log'),'pack.log'),
    @((Join-Path $dst 'unpack.log'),'unpack.log'),
    @((Join-Path $dst 'bank_only_pack.log'),'bank_only_pack.log'),
    @((Join-Path $dst 'bank_decompile.log'),'bank_decompile.log')
)
foreach ($item in $archiveItems) {
    Need (Test-Path -LiteralPath $item[0]) "Archive source missing: $($item[0])"
    Copy-Item -LiteralPath $item[0] -Destination (Join-Path $archive $item[1])
}
$archiveRows = @()
foreach ($file in Get-ChildItem $archive -File | Sort-Object Name) {
    $archiveRows += [pscustomobject]@{file=$file.Name;bytes=$file.Length;sha256=(Get-Hash256 $file.FullName)}
}
[ordered]@{version='V8.3';base='V8.2';archive=$archive;preview_sha256=$packageHash;files=$archiveRows;installed=$false} |
    ConvertTo-Json -Depth 12 | Set-Content (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$sumLines = @()
foreach ($file in Get-ChildItem $archive -File | Where-Object Name -ne 'SHA256SUMS.txt' | Sort-Object Name) {
    $sumLines += (Get-Hash256 $file.FullName) + '  ' + $file.Name
}
$sumLines | Set-Content (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII
$sumFailures = @()
foreach ($line in Get-Content (Join-Path $archive 'SHA256SUMS.txt')) {
    if ($line -match '^([A-Fa-f0-9]{64})  (.+)$') {
        $want = $Matches[1].ToUpperInvariant()
        $checkPath = Join-Path $archive $Matches[2]
        if (-not (Test-Path $checkPath) -or (Get-Hash256 $checkPath) -ne $want) { $sumFailures += $Matches[2] }
    } else { $sumFailures += 'invalid checksum line' }
}
Need ($sumFailures.Count -eq 0) "Archive hash verification failed: $($sumFailures -join ', ')"
Need ((Get-Hash256 (Join-Path $archive (Split-Path -Leaf $preview))) -eq $packageHash) 'Archived preview hash mismatch.'

Write-Output 'VERIFY V8.2 ORIGINALS UNCHANGED'
Need ((Get-Hash256 $srcPkg) -eq $srcPkgHash) 'V8.2 preview changed.'
CompareMap $srcPayloadMap (Map $srcPayload) 'V8.2 package payload'
CompareMap $srcAssetMap (Map $srcAssets) 'V8.2 source assets'
CompareMap $srcMetadataMap (Map $srcMetadata) 'V8.2 source metadata'

Write-Output '--- V8.3 BUILD COMPLETE ---'
Write-Output "TRANSMISSION=PASS SHIFTED_CURVES=$($shiftIds.Count) POINTS=$shiftPointCount SINGLE_SOUND=$verifiedSounds"
Write-Output 'MASTER_FADE=PASS POINTS=110:-80,125:0,300:0,330:-3,360:-9,390:-18,410:-30'
Write-Output 'PRESET=PASS MIN=110 MAX=410 INITIAL=150'
Write-Output 'GEARBOX_EXT_INT=PASS UNCHANGED'
Write-Output "CHECK_CAR=PASS EXIT=$check82Exit/$check83Exit DIFF=$($diagDiff.Count)"
Write-Output "ROUNDTRIP=PASS FILES=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"
Write-Output "PACKAGE=$preview BYTES=$packageBytes SHA256=$packageHash"
Write-Output "ARCHIVE=$archive FILES=$($archiveRows.Count) SUMS=$($sumLines.Count) VERIFIED=PASS"
Write-Output "ARCHIVE_MANIFEST_SHA256=$(Get-Hash256 (Join-Path $archive 'archive_manifest.json'))"
Write-Output "SHA256SUMS_SHA256=$(Get-Hash256 (Join-Path $archive 'SHA256SUMS.txt'))"
Write-Output 'INSTALLED=FALSE'
Write-Output 'RUNTIME_AUDITIONED=FALSE'
