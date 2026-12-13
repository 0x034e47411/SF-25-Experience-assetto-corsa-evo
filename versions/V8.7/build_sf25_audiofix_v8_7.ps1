$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if (Get-Variable PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) { $PSNativeCommandUseErrorActionPreference = $false }

$work = Join-Path (Get-Location).Path 'work'
$src = Join-Path $work 'sf25_audiofix_v8_6_project'
$srcPkg = 'D:\SF-25 Experience\versions\V8.6\SF25_Experience_audiofix_v8_6_preview.kspkg'
$srcRound = Join-Path $work 'sf25_audiofix_v8_6_roundtrip'
$srcDec = Join-Path $work 'v8_6_bank_decompiled'
$srcArchive = 'D:\SF-25 Experience\versions\V8.6'
$archiveRound = Join-Path $work 'v8_6_archive_package_roundtrip_check'
$dst = Join-Path $work 'sf25_audiofix_v8_7_project'
$pkg = Join-Path $work 'SF25_Experience_audiofix_v8_7_preview.kspkg'
$fmod = Join-Path $work 'sf25_audiofix_v8_7_fmodbank'
$round = Join-Path $work 'sf25_audiofix_v8_7_roundtrip'
$stage = Join-Path $work 'v8_7_bank_stage'
$bankPkg = Join-Path $work 'v8_7_bank_only.kspkg'
$dec = Join-Path $work 'v8_7_bank_decompiled'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'

$txRel = 'metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$txMeta = 'Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$txEventId = '{f1a4c148-e104-496d-ab2a-3fd4101b3372}'
$curveId = '{e3cc5229-fa80-4ed6-8274-eae8f1d118a2}'
$masterId = '{aca3a575-47e8-4a95-916e-775fdcb19fe0}'
$changedPointId = '{0601a83a-e4eb-4e94-877a-a21627b9a560}'
$gearRel = 'metadata\Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$gearMeta = 'Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$gearEventId = '{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}'
$gearGroupId = '{c1e797a9-e2c5-4b48-b550-9f1fc1563890}'
$stringsRel = 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
$bankRel = 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'

function Need([bool]$ok, [string]$message) { if (-not $ok) { throw $message } }
function Hash256([string]$path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant() }
function FileMap([string]$root) {
    Need (Test-Path -LiteralPath $root) "Missing map root: $root"
    $map = @{}
    foreach ($file in Get-ChildItem -LiteralPath $root -File -Recurse) {
        $relative = $file.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\')
        $map[$relative] = Hash256 $file.FullName
    }
    return ,$map
}
function FileDiff($before, $after) {
    $keys = @($before.Keys + $after.Keys | Sort-Object -Unique)
    $result = @()
    foreach ($key in $keys) {
        if (-not $before.ContainsKey($key)) { $result += [pscustomobject]@{file=$key;status='ADDED';before='';after=$after[$key]} }
        elseif (-not $after.ContainsKey($key)) { $result += [pscustomobject]@{file=$key;status='REMOVED';before=$before[$key];after=''} }
        elseif ($before[$key] -ne $after[$key]) { $result += [pscustomobject]@{file=$key;status='CHANGED';before=$before[$key];after=$after[$key]} }
    }
    return $result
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
function ObjectMap($doc) {
    $map = @{}
    foreach ($obj in $doc.SelectNodes('/objects/object')) { $map[$obj.GetAttribute('id')] = $obj }
    return ,$map
}
function GetValue($obj, [string]$name) {
    $node = $obj.SelectSingleNode("property[@name='$name']/value")
    Need ($null -ne $node) "Missing property $name on $($obj.GetAttribute('id'))."
    return [string]$node.InnerText
}
function SetValue($obj, [string]$name, [string]$value) {
    $node = $obj.SelectSingleNode("property[@name='$name']/value")
    Need ($null -ne $node) "Missing property $name on $($obj.GetAttribute('id'))."
    $node.InnerText = $value
}
function RelationshipIds($obj, [string]$name) {
    $node = $obj.SelectSingleNode("relationship[@name='$name']")
    if ($null -eq $node) { return ,@() }
    $ids = @()
    foreach ($entry in $node.SelectNodes('destination')) { $ids += $entry.InnerText.Trim() }
    return ,$ids
}
function Number([string]$value) { [double]::Parse($value, [Globalization.CultureInfo]::InvariantCulture) }
function CurvePoints($objects, $curve) {
    Need ($null -ne $curve) 'Master AutomationCurve missing.'
    $result = @()
    foreach ($id in (RelationshipIds $curve 'automationPoints')) {
        Need ($objects.ContainsKey($id)) "Master curve point missing: $id"
        $point = $objects[$id]
        $result += [pscustomobject]@{id=$id;x=(Number (GetValue $point 'position'));y=(Number (GetValue $point 'value'))}
    }
    return ,$result
}
function AssertCurve([string]$path, $expected, [string]$label) {
    $doc = ReadXml $path
    $objects = ObjectMap $doc
    Need ($objects.ContainsKey($curveId)) "$label Master curve ID missing."
    $points = CurvePoints $objects $objects[$curveId]
    Need ($points.Count -eq $expected.Count) "$label expected $($expected.Count) points, found $($points.Count)."
    for ($i=0; $i -lt $expected.Count; $i++) {
        Need ($points[$i].x -eq [double]$expected[$i].x -and $points[$i].y -eq [double]$expected[$i].y) "$label curve point mismatch at index $i."
    }
    $master = $objects[$masterId]
    Need ($null -ne $master -and $master.GetAttribute('class') -eq 'EventMixerMaster') "$label EventMixerMaster missing."
    $attached = $false
    foreach ($id in (RelationshipIds $master 'automators')) {
        Need ($objects.ContainsKey($id)) "$label Master automator missing: $id"
        $automator = $objects[$id]
        if ((GetValue $automator 'nameOfPropertyBeingAutomated') -eq 'volume' -and ((RelationshipIds $automator 'automationCurves') -contains $curveId)) { $attached = $true }
    }
    Need $attached "$label Master volume curve attachment missing."
    return ,$points
}
function AssertGearbox([string]$path, [string]$expected) {
    $doc = ReadXml $path
    $event = $doc.SelectSingleNode('/objects/object[@class="Event"]')
    Need ($null -ne $event -and $event.GetAttribute('id') -eq $gearEventId) 'Gearbox Event GUID mismatch.'
    Need ((GetValue $event 'name') -ceq 'gearbox') 'Gearbox Event name mismatch.'
    $groups = @($doc.SelectNodes('/objects/object[@class="EventMixerGroup"]'))
    Need ($groups.Count -eq 1 -and $groups[0].GetAttribute('id') -eq $gearGroupId) 'Gearbox EventMixerGroup mismatch.'
    Need ((GetValue $groups[0] 'volume') -ceq $expected) "Gearbox EventMixerGroup volume mismatch; expected $expected."
    return $doc
}
function PropertiesXml($obj) { return (@($obj.SelectNodes('property') | ForEach-Object { $_.OuterXml }) -join '') }
function RelationshipsXmlExcept($obj, [string]$exceptName) {
    return (@($obj.SelectNodes('relationship') | Where-Object { $_.GetAttribute('name') -ne $exceptName } | ForEach-Object { $_.OuterXml }) -join '')
}
function AssertArchiveChecksums([string]$archive) {
    $sumPath = Join-Path $archive 'SHA256SUMS.txt'
    Need (Test-Path -LiteralPath $sumPath) 'V8.6 SHA256SUMS.txt missing.'
    $failures = @()
    foreach ($line in Get-Content -LiteralPath $sumPath -Encoding ASCII) {
        if ($line -notmatch '^([A-Fa-f0-9]{64})  (.+)$') { $failures += 'INVALID_LINE'; continue }
        $filePath = Join-Path $archive $Matches[2]
        if (-not (Test-Path -LiteralPath $filePath) -or (Hash256 $filePath) -ne $Matches[1].ToUpperInvariant()) { $failures += $Matches[2] }
    }
    Need ($failures.Count -eq 0) "V8.6 archive checksum failures: $($failures -join ', ')."
}

Write-Output 'V8.7 PREFLIGHT'
foreach ($path in @($src,$srcPkg,$srcRound,$srcDec,$archiveRound,(Join-Path $src 'V8.6_manifest.json'),(Join-Path $srcArchive 'SHA256SUMS.txt'),$ace)) {
    Need (Test-Path -LiteralPath $path) "Required V8.6 input missing: $path"
}
foreach ($path in @($dst,$pkg,$fmod,$round,$stage,$bankPkg,$dec)) {
    Need (-not (Test-Path -LiteralPath $path)) "V8.7 output exists; refusing overwrite: $path"
}
$baseManifest = Get-Content -LiteralPath (Join-Path $src 'V8.6_manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
Need ($baseManifest.version -eq 'V8.6' -and $baseManifest.base_version -eq 'V8.5' -and $baseManifest.installed -eq $false) 'V8.6 manifest identity or install state invalid.'
$basePkgHash = Hash256 $srcPkg
$basePkgBytes = (Get-Item -LiteralPath $srcPkg).Length
Need ($baseManifest.package.sha256 -eq $basePkgHash -and [long]$baseManifest.package.bytes -eq $basePkgBytes) 'V8.6 preview package differs from manifest.'
$archivedBasePkg = Join-Path $srcArchive (Split-Path -Leaf $srcPkg)
Need (Test-Path -LiteralPath $archivedBasePkg) 'Archived V8.6 preview package missing.'
Need ((Hash256 $archivedBasePkg) -eq $basePkgHash) 'Archived V8.6 package SHA-256 mismatch.'
Need ((Get-Item $archivedBasePkg).LastWriteTimeUtc -eq (Get-Item $srcPkg).LastWriteTimeUtc) 'V8.6 archive timestamp mismatch.'
AssertArchiveChecksums $srcArchive

$sourcePayload = Join-Path $src '_package_payload'
$sourceAssets = Join-Path $src 'assets'
$sourceMetadata = Join-Path $src 'metadata'
$basePayloadMap = FileMap $sourcePayload
$baseRoundMap = FileMap $srcRound
$archiveRoundMap = FileMap $archiveRound
$baseAssetMap = FileMap $sourceAssets
$baseMetadataMap = FileMap $sourceMetadata
Need ($basePayloadMap.Count -eq 516 -and $baseRoundMap.Count -eq 516) 'V8.6 payload/roundtrip count mismatch.'
Need (@(FileDiff $basePayloadMap $baseRoundMap).Count -eq 0) 'V8.6 payload and roundtrip differ.'
Need ($archiveRoundMap.Count -eq 516 -and @(FileDiff $basePayloadMap $archiveRoundMap).Count -eq 0) 'Archived V8.6 package does not unpack to the source payload.'
Need ($baseAssetMap.Count -eq 688) "Unexpected V8.6 source asset count: $($baseAssetMap.Count)."
$baseStringsHash = $basePayloadMap[$stringsRel]
Need ($null -ne $baseStringsHash) 'V8.6 strings bank missing.'

$baseTxPath = Join-Path $src $txRel
$baseGearPath = Join-Path $src $gearRel
$baseCurve = @(
    [pscustomobject]@{x=0.0;y=-80.0},
    [pscustomobject]@{x=70.0;y=-20.0},
    [pscustomobject]@{x=150.0;y=0.0},
    [pscustomobject]@{x=300.0;y=0.0},
    [pscustomobject]@{x=330.0;y=-3.0},
    [pscustomobject]@{x=360.0;y=-9.0},
    [pscustomobject]@{x=390.0;y=-18.0},
    [pscustomobject]@{x=410.0;y=-30.0}
)
$wantCurve = @(
    [pscustomobject]@{x=0.0;y=-80.0},
    [pscustomobject]@{x=110.0;y=-80.0},
    [pscustomobject]@{x=150.0;y=0.0},
    [pscustomobject]@{x=300.0;y=0.0},
    [pscustomobject]@{x=330.0;y=-3.0},
    [pscustomobject]@{x=360.0;y=-9.0},
    [pscustomobject]@{x=390.0;y=-18.0},
    [pscustomobject]@{x=410.0;y=-30.0}
)
[void](AssertCurve $baseTxPath $baseCurve 'V8.6 source')
[void](AssertGearbox $baseGearPath '-80')
$baseGearHash = Hash256 $baseGearPath
Write-Output "BASE=PASS VERSION=V8.6 PACKAGE_BYTES=$basePkgBytes PACKAGE_SHA256=$basePkgHash PAYLOAD=$($basePayloadMap.Count) ASSETS=$($baseAssetMap.Count) GEARBOX_DB=-80"

Write-Output 'CLONE V8.6 PROJECT AND EDIT ONE TRANSMISSION MASTER POINT'
New-Item -ItemType Directory -Path $dst | Out-Null
foreach ($folder in @('assets','metadata','_bank','_package_payload')) {
    Copy-Item -LiteralPath (Join-Path $src $folder) -Destination $dst -Recurse
}
Copy-Item -LiteralPath (Join-Path $src 'master_bank.fspro') -Destination $dst
$txPath = Join-Path $dst $txRel
$txDoc = ReadXml $txPath
$txObjects = ObjectMap $txDoc
$txEventNode = $txDoc.SelectSingleNode('/objects/object[@class="Event"]')
Need ($null -ne $txEventNode -and $txEventNode.GetAttribute('id') -eq $txEventId) 'Transmission Event GUID mismatch.'
Need ($txObjects.ContainsKey($curveId) -and $txObjects.ContainsKey($changedPointId)) 'Transmission Master curve or target point missing.'
$masterPoint = $txObjects[$changedPointId]
Need ($masterPoint.GetAttribute('class') -ceq 'AutomationPoint') 'Target curve point class mismatch.'
Need ((GetValue $masterPoint 'position') -ceq '70' -and (GetValue $masterPoint 'value') -ceq '-20') 'V8.6 target point does not match expected 70:-20.'
SetValue $masterPoint 'position' '110'
SetValue $masterPoint 'value' '-80'
WriteXml $txDoc $txPath
$editedObjects = ObjectMap (ReadXml $txPath)
Need ($editedObjects.Count -eq $txObjects.Count) 'Transmission object count changed.'
foreach ($id in $txObjects.Keys) {
    if ($id -eq $changedPointId) {
        $old = $txObjects[$id].CloneNode($true)
        $new = $editedObjects[$id].CloneNode($true)
        SetValue $old 'position' '__POSITION__'; SetValue $old 'value' '__VALUE__'
        SetValue $new 'position' '__POSITION__'; SetValue $new 'value' '__VALUE__'
        Need ($old.OuterXml -ceq $new.OuterXml) 'Target point received unrelated XML changes.'
        Need ((GetValue $editedObjects[$id] 'position') -ceq '110' -and (GetValue $editedObjects[$id] 'value') -ceq '-80') 'Edited point is not 110:-80.'
    } else {
        Need ($txObjects[$id].OuterXml -ceq $editedObjects[$id].OuterXml) "Unexpected Transmission object changed: $id"
    }
}
[void](AssertCurve $txPath $wantCurve 'V8.7 source')
AssertGearbox (Join-Path $dst $gearRel) '-80' | Out-Null
$editAssetMap = FileMap (Join-Path $dst 'assets')
$editMetadataMap = FileMap (Join-Path $dst 'metadata')
Need (@(FileDiff $baseAssetMap $editAssetMap).Count -eq 0) 'Source assets changed during V8.7 edit.'
$sourceMetadataDiff = @(FileDiff $baseMetadataMap $editMetadataMap)
$sourceChanged = @($sourceMetadataDiff | Where-Object status -eq 'CHANGED')
$sourceOther = @($sourceMetadataDiff | Where-Object status -ne 'CHANGED')
Need ($sourceChanged.Count -eq 1 -and $sourceChanged[0].file -eq $txMeta -and $sourceOther.Count -eq 0) 'Source metadata changes exceed Transmission Event XML.'
Need ((Hash256 (Join-Path $dst $gearRel)) -eq $baseGearHash) 'Gearbox source metadata changed.'
Need (@(FileDiff $basePayloadMap (FileMap (Join-Path $dst '_package_payload'))).Count -eq 0) 'Package payload changed before FMOD compile.'
Write-Output 'SOURCE_EDIT=PASS ONE_POINT=70:-20_TO_110:-80 POINTS=8 GEARBOX=-80 ASSETS_IDENTICAL=TRUE'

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
$payloadBank = Join-Path $payload $bankRel
$payloadStrings = Join-Path $payload $stringsRel
Copy-Item -LiteralPath $builtBank.FullName -Destination (Join-Path $dst '_bank\master_bank_template.bank') -Force
Copy-Item -LiteralPath $builtBank.FullName -Destination $payloadBank -Force
Need ((Hash256 $payloadStrings) -eq $baseStringsHash) 'V8.7 strings bank changed.'
$payloadMap = FileMap $payload
$payloadDiff = @(FileDiff $basePayloadMap $payloadMap)
$payloadChanged = @($payloadDiff | Where-Object status -eq 'CHANGED')
$payloadOther = @($payloadDiff | Where-Object status -ne 'CHANGED')
Need ($payloadMap.Count -eq 516 -and $payloadChanged.Count -eq 1 -and $payloadChanged[0].file -eq $bankRel -and $payloadOther.Count -eq 0) 'Package payload changed outside master_bank.bank.'
Get-ChildItem -LiteralPath $payload -File -Recurse | ForEach-Object {
    $relative = $_.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\')
    [pscustomobject]@{file=$relative;bytes=$_.Length;sha256=(Hash256 $_.FullName)}
} | Sort-Object file | Export-Csv (Join-Path $dst 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8
$bankHash = Hash256 $payloadBank
Write-Output "FMODBANK=PASS EXIT=$fmodExit BANK_SHA256=$bankHash STRINGS_IDENTICAL=TRUE"

Write-Output 'PACK V8.7 PREVIEW'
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
$packageBytes = (Get-Item -LiteralPath $pkg).Length
Write-Output "PREVIEW_PACK=PASS EXIT=$packExit BYTES=$packageBytes SHA256=$packageHash"

Write-Output 'ACEConv PACKAGE ROUNDTRIP'
& $ace unpack $pkg $round *> (Join-Path $dst 'unpack.log')
$unpackExit = $LASTEXITCODE
Need ($unpackExit -eq 0 -and (Test-Path -LiteralPath $round)) "aceconv unpack exit code $unpackExit."
$roundMap = FileMap $round
$roundDiff = @(FileDiff $payloadMap $roundMap)
Need ($payloadMap.Count -eq 516 -and $roundMap.Count -eq 516 -and $roundDiff.Count -eq 0) "V8.7 roundtrip mismatch: payload=$($payloadMap.Count), roundtrip=$($roundMap.Count), diff=$($roundDiff.Count)."
$roundRows = foreach ($key in ($roundMap.Keys | Sort-Object)) {
    [pscustomobject]@{file=$key;payload_sha256=$payloadMap[$key];unpacked_sha256=$roundMap[$key];result='IDENTICAL'}
}
$roundRows | Export-Csv (Join-Path $dst 'roundtrip_file_hashes.csv') -NoTypeInformation -Encoding UTF8
[ordered]@{result='PASS';base_version='V8.6';package=$pkg;package_sha256=$packageHash;files=$roundMap.Count;added=0;removed=0;sha256_mismatches=0;aceconv_vorbis='0.8'} |
    ConvertTo-Json -Depth 8 | Set-Content (Join-Path $dst 'roundtrip_report.json') -Encoding UTF8
Write-Output "ROUNDTRIP=PASS EXIT=$unpackExit FILES=$($roundMap.Count) ADDED=0 REMOVED=0 SHA_MISMATCH=0"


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

Write-Output 'VERIFY INDEPENDENT DECOMPILE'
$compiledTxPath = Join-Path $dec $txRel
$baseCompiledTxPath = Join-Path $srcDec $txRel
$compiledGearPath = Join-Path $dec $gearRel
$baseCompiledGearPath = Join-Path $srcDec $gearRel
Need (Test-Path -LiteralPath $compiledTxPath) 'V8.7 compiled Transmission XML missing.'
Need (Test-Path -LiteralPath $baseCompiledTxPath) 'V8.6 compiled Transmission XML missing.'
Need (Test-Path -LiteralPath $compiledGearPath) 'V8.7 compiled Gearbox XML missing.'
Need (Test-Path -LiteralPath $baseCompiledGearPath) 'V8.6 compiled Gearbox XML missing.'
[void](AssertCurve $compiledTxPath $wantCurve 'V8.7 decompiled')
AssertGearbox $compiledGearPath '-80' | Out-Null
Need ((Hash256 $compiledGearPath) -eq (Hash256 $baseCompiledGearPath)) 'Compiled Gearbox metadata changed.'

$baseCompiledTx = ReadXml $baseCompiledTxPath
$newCompiledTx = ReadXml $compiledTxPath
$baseCompiledObjects = ObjectMap $baseCompiledTx
$newCompiledObjects = ObjectMap $newCompiledTx
Need ($baseCompiledObjects.Count -eq $newCompiledObjects.Count) 'Compiled Transmission object count changed.'
$baseCompiledPoints = CurvePoints $baseCompiledObjects $baseCompiledObjects[$curveId]
$newCompiledPoints = CurvePoints $newCompiledObjects $newCompiledObjects[$curveId]
Need ($baseCompiledPoints.Count -eq 8 -and $newCompiledPoints.Count -eq 8) 'Compiled Master point count changed.'
Need (@($newCompiledPoints | ForEach-Object id | Select-Object -Unique).Count -eq 8) 'Compiled Master curve has duplicate point references.'
$basePointIds = @($baseCompiledPoints | ForEach-Object id)
$newPointIds = @($newCompiledPoints | ForEach-Object id)
$baseNonPointIds = @($baseCompiledObjects.Keys | Where-Object { $basePointIds -notcontains $_ } | Sort-Object)
$newNonPointIds = @($newCompiledObjects.Keys | Where-Object { $newPointIds -notcontains $_ } | Sort-Object)
Need (($baseNonPointIds -join '|') -eq ($newNonPointIds -join '|')) 'Compiled Transmission non-point object IDs changed.'
foreach ($id in $baseNonPointIds) {
    if ($id -eq $curveId) {
        Need ($baseCompiledObjects[$id].GetAttribute('class') -ceq $newCompiledObjects[$id].GetAttribute('class')) 'Compiled Master curve class changed.'
        Need ((PropertiesXml $baseCompiledObjects[$id]) -ceq (PropertiesXml $newCompiledObjects[$id])) 'Compiled Master curve properties changed.'
        Need ((RelationshipsXmlExcept $baseCompiledObjects[$id] 'automationPoints') -ceq (RelationshipsXmlExcept $newCompiledObjects[$id] 'automationPoints')) 'Compiled Master curve non-point relationships changed.'
    } else {
        Need ($baseCompiledObjects[$id].OuterXml -ceq $newCompiledObjects[$id].OuterXml) "Unrelated compiled Transmission object changed: $id"
    }
}
for ($i=0; $i -lt 8; $i++) {
    $oldPoint = $baseCompiledObjects[$basePointIds[$i]]
    $newPoint = $newCompiledObjects[$newPointIds[$i]]
    if ($i -eq 1) {
        $oldCopy = $oldPoint.CloneNode($true)
        $newCopy = $newPoint.CloneNode($true)
        SetValue $oldCopy 'position' '__POSITION__'; SetValue $oldCopy 'value' '__VALUE__'
        SetValue $newCopy 'position' '__POSITION__'; SetValue $newCopy 'value' '__VALUE__'
        Need ($oldCopy.OuterXml -ceq $newCopy.OuterXml) 'Compiled target point changed beyond position/value.'
        Need ((Number (GetValue $newPoint 'position')) -eq 110 -and (Number (GetValue $newPoint 'value')) -eq -80) 'Compiled changed point is not 110:-80.'
    } else {
        Need ($oldPoint.OuterXml -ceq $newPoint.OuterXml) "Unrelated compiled Master point changed at index $i."
    }
}
$compiledMetadataBase = FileMap (Join-Path $srcDec 'metadata')
$compiledMetadataNew = FileMap (Join-Path $dec 'metadata')
$compiledMetadataDiff = @(FileDiff $compiledMetadataBase $compiledMetadataNew)
$compiledChanged = @($compiledMetadataDiff | Where-Object status -eq 'CHANGED')
$compiledOther = @($compiledMetadataDiff | Where-Object status -ne 'CHANGED')
Need ($compiledChanged.Count -eq 1 -and $compiledChanged[0].file -eq $txMeta -and $compiledOther.Count -eq 0) 'Compiled metadata changes exceed Transmission Event XML.'
$compiledMetadataDiff | Export-Csv (Join-Path $dst 'compiled_metadata_diff.csv') -NoTypeInformation -Encoding UTF8
$oldPcm = FileMap (Join-Path $srcDec 'assets\master_bank')
$newPcm = FileMap (Join-Path $dec 'assets\master_bank')
$pcmDiff = @(FileDiff $oldPcm $newPcm)
Need ($oldPcm.Count -eq 687 -and $newPcm.Count -eq 687 -and $pcmDiff.Count -eq 0) 'Decoded PCM hashes changed.'
Write-Output "DECOMPILE=PASS BANK_ONLY_PACK_EXIT=$bankPackExit FMOD_DECOMPILE_EXIT=$decompileExit CURVE_POINTS=8 COMPILED_META_DIFF=1 PCM=687/0 GEARBOX=-80"

Write-Output 'VERIFY V8.6 INPUTS REMAIN UNCHANGED'
Need ((Hash256 $srcPkg) -eq $basePkgHash) 'V8.6 preview package changed during V8.7 build.'
Need (@(FileDiff $basePayloadMap (FileMap $sourcePayload)).Count -eq 0) 'V8.6 source package payload changed.'
Need (@(FileDiff $baseAssetMap (FileMap $sourceAssets)).Count -eq 0) 'V8.6 source assets changed.'
Need (@(FileDiff $baseMetadataMap (FileMap $sourceMetadata)).Count -eq 0) 'V8.6 source metadata changed.'
Need (@(FileDiff $baseRoundMap (FileMap $srcRound)).Count -eq 0) 'V8.6 source roundtrip changed.'
Need (@(FileDiff $basePayloadMap (FileMap $archiveRound)).Count -eq 0) 'V8.6 archive package roundtrip changed.'
Need ((Hash256 $archivedBasePkg) -eq $basePkgHash) 'Archived V8.6 preview package changed.'

Write-Output 'WRITE V8.7 MANIFEST AND REPORTS'
$curveText = @($wantCurve | ForEach-Object { '{0}:{1}' -f $_.x,$_.y }) -join ','
$manifest = [ordered]@{
    version='V8.7'
    base_version='V8.6'
    built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
    source_preview_sha256=$basePkgHash
    source_preview_bytes=$basePkgBytes
    build_tool=$ace
    aceconv_bank_vorbis='0.8'
    changes=[ordered]@{
        only='Transmission Event Master volume AutomationCurve second point'
        event_name='transmission'
        event_guid=$txEventId
        master_curve_id=$curveId
        changed_existing_point_id=$changedPointId
        before='70:-20'
        after='110:-80'
        master_curve=$curveText
        point_count=8
        added_points=0
        removed_points=0
        preserved_high_fade='300:0,330:-3,360:-9,390:-18,410:-30'
        gearbox_event_changed=$false
        gearbox_event_mixer_group_volume_db=-80
    }
    preserved=[ordered]@{
        source_assets=$baseAssetMap.Count
        source_asset_hash_mismatches=0
        source_metadata_changed_files=$sourceChanged.Count
        source_metadata_changed_path=$txMeta
        compiled_metadata_changed_files=$compiledChanged.Count
        compiled_metadata_changed_path=$txMeta
        decoded_pcm_files=$oldPcm.Count
        decoded_pcm_hash_mismatches=0
        gearbox_source_metadata_unchanged=$true
        gearbox_compiled_metadata_unchanged=$true
        strings_bank_sha256=$baseStringsHash
        payload_files=$payloadMap.Count
        payload_changed_file=$bankRel
    }
    roundtrip=[ordered]@{files=$roundMap.Count;added=0;removed=0;sha256_mismatches=0;result='PASS'}
    decompile=[ordered]@{
        bank_only_pack_exit=$bankPackExit
        fmod_decompile_exit=$decompileExit
        compiled_metadata_differences=1
        decoded_pcm_files=$oldPcm.Count
        pcm_hash_mismatches=0
        transmission_master_points=8
        gearbox_group_volume_db=-80
        result='PASS'
    }
    package=[ordered]@{path=$pkg;bytes=$packageBytes;sha256=$packageHash;bank_sha256=$bankHash}
    installed=$false
    runtime_auditioned=$false
}
$manifest | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $dst 'V8.7_manifest.json') -Encoding UTF8
$manifest | ConvertTo-Json -Depth 20 | Set-Content (Join-Path $dst 'build_manifest.json') -Encoding UTF8
[ordered]@{
    version='V8.7'
    base_version='V8.6'
    scope='Transmission Event Master volume AutomationCurve second point only'
    event_guid=$txEventId
    master_curve_id=$curveId
    changed_point_id=$changedPointId
    before=@('0:-80','70:-20','150:0','300:0','330:-3','360:-9','390:-18','410:-30')
    after=@('0:-80','110:-80','150:0','300:0','330:-3','360:-9','390:-18','410:-30')
    gearbox=@{event_preserved=$true;group_volume_db=-80;changed=$false}
    other_changes=@()
    installed=$false
    runtime_auditioned=$false
} | ConvertTo-Json -Depth 12 | Set-Content (Join-Path $dst 'changes.json') -Encoding UTF8
@(
    '# Ferrari SF-25 Sound Edition V8.7 Preview'
    ''
    '- 基底：V8.6 Preview。'
    '- 唯一修改：Transmission Event 的 Master volume 曲線第二個既有控制點由 70:-20 改為 110:-80 dB。'
    '- 曲線保留八點：0:-80、110:-80、150:0、300:0、330:-3、360:-9、390:-18、410:-30。'
    '- 300 以上的衰減節點完整保留。'
    '- Gearbox EventMixerGroup.volume 維持 -80 dB，Event 與其他物件均保留。'
    '- Source assets 688 個全部與 V8.6 雜湊相同。'
    '- aceconv Preview pack/unpack roundtrip 516 個檔案，SHA-256 mismatch 0。'
    '- Bank-only pack/decompile 後逐點核對 Master 曲線；Gearbox -80 dB、687 個解碼 PCM 及其他 compiled metadata 均通過。'
    '- 未安裝；未進行遊戲內播放或 A/B 聽感測試。'
) | Set-Content (Join-Path $dst 'README.md') -Encoding UTF8
$report = @(
    '# Ferrari SF-25 Sound Edition V8.7 驗證報告'
    ''
    ('日期：' + (Get-Date).ToString('yyyy-MM-dd') + '（Asia/Taipei）')
    '基底：V8.6 Preview。'
    '修改範圍：僅 Transmission Event Master volume AutomationCurve 的第二個既有控制點。'
    ''
    '## Transmission Master Fade'
    ''
    '- V8.6：0:-80、70:-20、150:0、300:0、330:-3、360:-9、390:-18、410:-30 dB。'
    '- V8.7：0:-80、110:-80、150:0、300:0、330:-3、360:-9、390:-18、410:-30 dB。'
    '- 僅將既有點 70:-20 改為 110:-80；曲線維持八點，沒有新增或刪除 AutomationPoint。'
    '- 300 以上衰減保留：300:0、330:-3、360:-9、390:-18、410:-30 dB。'
    ''
    '## Gearbox 與保留項目'
    ''
    '- Gearbox EventMixerGroup.volume 維持 -80 dB；來源及獨立反編譯後 metadata 均與 V8.6 相同。'
    ('- ' + $baseAssetMap.Count + ' 個 source assets SHA-256 全部相同；' + $oldPcm.Count + ' 個解碼 PCM SHA-256 全部相同。')
    '- master_bank.strings.bank SHA-256 與 V8.6 相同。'
    '- Package payload 516 個檔案，只有 master_bank.bank 改變。'
    ''
    '## 建置與驗證'
    ''
    ('- aceconv fmodbank exit：' + $fmodExit + '；Preview pack exit：' + $packExit + '。')
    ('- aceconv unpack roundtrip：' + $roundMap.Count + ' 個檔案，added 0、removed 0、SHA-256 mismatch 0。')
    ('- Bank-only pack/decompile exit：' + $bankPackExit + '/' + $decompileExit + '；Master 曲線八點逐點通過。')
    '- Compiled metadata 僅 Transmission Event XML 一份改變；Gearbox compiled XML 完全相同。'
    ('- Preview：' + $pkg)
    ('- Package：' + $packageBytes + ' bytes；SHA-256：' + $packageHash)
    ('- master_bank.bank SHA-256：' + $bankHash)
    ''
    '## 尚待執行期驗證'
    ''
    '- 未安裝，尚未進行遊戲內播放、音量實際輸入單位或 A/B 聽感驗證。'
)
$report | Set-Content (Join-Path $dst 'V8.7_verified_report_zh-TW.md') -Encoding UTF8
$gate = @(
    '# V8.7 Gate 表'
    ''
    '| 項目 | 驗收條件 | 結果 | 判定 |'
    '|---|---|---|---|'
    ('| 基底 | V8.6 Preview SHA-256 相符 | ' + $basePkgHash + ' | PASS |')
    '| Transmission Master 低端 | 0:-80、110:-80、150:0 | Source XML / decompile 逐點相同 | PASS |'
    '| Transmission Master 高端 | 300:0、330:-3、360:-9、390:-18、410:-30 | 全數保留 | PASS |'
    '| 曲線結構 | 8 點；新增 0、刪除 0 | Source / decompile 核對通過 | PASS |'
    '| Gearbox | EventMixerGroup.volume=-80 dB | Source / compiled metadata 相同 | PASS |'
    '| Source metadata | 僅 Transmission Event XML 改變 | 1 file | PASS |'
    '| Compiled metadata | 僅 Transmission Event XML 改變 | 1 file | PASS |'
    ('| Source assets / PCM | ' + $baseAssetMap.Count + ' assets、' + $oldPcm.Count + ' PCM | 0 hash mismatch | PASS |')
    '| strings.bank | 與 V8.6 相同 | SHA-256 identical | PASS |'
    ('| aceconv roundtrip | 516 files、missing 0、extra 0、hash mismatch 0 | ' + $roundMap.Count + '/0/0/0 | PASS |')
    ('| Bank-only decompile | Master 8 點、Gearbox -80 dB、PCM identical | exit ' + $bankPackExit + '/' + $decompileExit + ' | PASS |')
    '| 安裝 | 不安裝 | false | PASS |'
    '| Runtime 聽感 | 尚未執行遊戲內測試 | 待驗證 | PENDING |'
)
$gate | Set-Content (Join-Path $dst 'V8.7_gate_table_zh-TW.md') -Encoding UTF8
@(
    'Ferrari SF-25 Sound Edition V8.7 Preview'
    ('Base_SHA256=' + $basePkgHash)
    ('Package=' + (Split-Path -Leaf $pkg))
    ('Bytes=' + $packageBytes)
    ('SHA256=' + $packageHash)
    ('Bank_SHA256=' + $bankHash)
    ('Transmission_Master_Curve=' + $curveText)
    'Transmission_Master_Points=8;Changed_Existing_Point=70:-20_to_110:-80;Added=0;Removed=0'
    'Gearbox_EventMixerGroup_Volume_dB=-80;Changed=false'
    ('Source_Metadata_Changed=' + $sourceChanged.Count)
    ('Compiled_Metadata_Changed=' + $compiledChanged.Count)
    ('Source_Assets=' + $baseAssetMap.Count + ';Hash_Mismatches=0')
    ('Decoded_PCM=' + $oldPcm.Count + ';Hash_Mismatches=0')
    ('Roundtrip=' + $roundMap.Count + ';Added=0;Removed=0;SHA256_Mismatch=0')
    ('BankOnlyPack_Exit=' + $bankPackExit)
    ('FMOD_Decompile_Exit=' + $decompileExit)
    'Installed=false'
    'Runtime_Auditioned=false'
) | Set-Content (Join-Path $dst 'build_log.txt') -Encoding UTF8
Write-Output 'V8.7 BUILD AND VERIFICATION PASS'
Write-Output "BASE_PACKAGE_SHA256=$basePkgHash"
Write-Output "PACKAGE=$pkg"
Write-Output "PACKAGE_BYTES=$packageBytes"
Write-Output "PACKAGE_SHA256=$packageHash"
Write-Output "BANK_SHA256=$bankHash"
Write-Output "SOURCE_METADATA_CHANGED=$($sourceChanged.Count) ($txMeta)"
Write-Output "COMPILED_METADATA_CHANGED=$($compiledChanged.Count) ($txMeta)"
Write-Output "SOURCE_ASSETS=$($baseAssetMap.Count) IDENTICAL=TRUE"
Write-Output "DECODED_PCM=$($oldPcm.Count) HASH_MISMATCH=0"
Write-Output "ROUNDTRIP=$($roundMap.Count) HASH_MISMATCH=0"
Write-Output "TRANSMISSION_CURVE=$curveText"
Write-Output 'GEARBOX_VOLUME_DB=-80 GEARBOX_CHANGED=false'
Write-Output 'INSTALLED=false RUNTIME_AUDITIONED=false'


