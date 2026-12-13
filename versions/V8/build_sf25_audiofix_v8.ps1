$ErrorActionPreference = 'Stop'
$work = Join-Path (Get-Location) 'work'
$base = Join-Path $work 'sf25_audiofix_v7_7_project'
$v75 = Join-Path $work 'sf25_audiofix_v7_5_project'
$basePkg = Join-Path $work 'SF25_Experience_audiofix_v7_7_preview.kspkg'
$preview = Join-Path $work 'SF25_Experience_audiofix_v8_preview.kspkg'
$target = Join-Path $work 'sf25_audiofix_v8_project'
$fmodOut = Join-Path $work 'sf25_audiofix_v8_fmodbank'
$baseUnpack = Join-Path $work 'v8_v7_7_baseline_roundtrip'
$roundtrip = Join-Path $work 'sf25_audiofix_v8_roundtrip'
$bankStage = Join-Path $work 'v8_bank_stage'
$bankPkg = Join-Path $work 'v8_bank_only.kspkg'
$decompile = Join-Path $work 'v8_bank_decompiled'
$archive = 'D:\SF-25 Experience\versions\V8'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$verifier = Join-Path $work 'verify_v8_gearbox_bank.py'
$scriptPath = Join-Path $work 'build_sf25_audiofix_v8.ps1'
$tx = 'metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$gear = 'metadata\Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$ext = 'metadata\Event\{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml'
$int = 'metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
$preset = 'metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
$speed = '{16d083f2-76f7-4605-b2eb-52bdd8f44b31}'
$speedProxy = '{cfffc66a-5b6d-40d1-9049-bc7223d10971}'
$gearUp = '{2eb71a9c-a5e7-4c60-ac44-39b2ddb5d4d3}'
$gearDown = '{e1114a56-0671-439c-8db1-255def67f71b}'
$gearUpProxy = '{aac40c39-f519-4c1f-88cf-baaecea38d4e}'
$gearDownProxy = '{7b6f8632-d40b-415a-893f-af463544b110}'
$conditions = @('{48cb86d8-e022-462a-9f0a-dc6bd61ec843}', '{ce3a752f-4feb-4935-9fee-2d4c11a6009b}')
$spatialiser = '{ac381696-5486-4755-984e-51c919b1dc6d}'
$txMixer = '{a274aa75-9c10-4674-9a36-767c27d86239}'
$leakCurve = '{e3cc5229-fa80-4ed6-8274-eae8f1d118a2}'
$expectedBaseHash = '8FE095C49D0CD56B55547844C0D0D002AA4C88E1D07647CFD7F840739DC472DE'

function Need([bool]$ok, [string]$message) { if (-not $ok) { throw $message } }
function Hash([string]$path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant() }
function Map([string]$root) {
    $m = @{}
    foreach ($f in Get-ChildItem -LiteralPath $root -File -Recurse) {
        $r = $f.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\')
        $m[$r] = Hash $f.FullName
    }
    return ,$m
}
function Xml([string]$path) {
    $d = New-Object System.Xml.XmlDocument
    $d.PreserveWhitespace = $true
    $d.Load((Resolve-Path -LiteralPath $path))
    return $d
}
function SaveXml([System.Xml.XmlDocument]$d, [string]$path) {
    $s = New-Object System.Xml.XmlWriterSettings
    $s.Encoding = New-Object System.Text.UTF8Encoding($false)
    $s.Indent = $false
    $s.NewLineHandling = [System.Xml.NewLineHandling]::None
    $w = [System.Xml.XmlWriter]::Create($path, $s)
    try { $d.Save($w) } finally { $w.Dispose() }
}
function Objects([System.Xml.XmlDocument]$d) {
    $m = @{}
    foreach ($o in $d.SelectNodes('/objects/object')) { $m[$o.GetAttribute('id')] = $o }
    return ,$m
}
function Value([System.Xml.XmlElement]$o, [string]$name) {
    $v = $o.SelectSingleNode("property[@name='$name']/value")
    if ($null -eq $v) { throw "Property '$name' missing on $($o.GetAttribute('id'))" }
    return [string]$v.InnerText
}
function SetValue([System.Xml.XmlElement]$o, [string]$name, [string]$value) {
    $v = $o.SelectSingleNode("property[@name='$name']/value")
    if ($null -eq $v) { throw "Property '$name' missing on $($o.GetAttribute('id'))" }
    $v.InnerText = $value
}
function Destinations([System.Xml.XmlElement]$o, [string]$name) {
    $r = $o.SelectSingleNode("relationship[@name='$name']")
    if ($null -eq $r) { return ,@() }
    $values = @()
    foreach ($node in $r.SelectNodes('destination')) { $values += ([string]$node.InnerText).Trim() }
    return ,$values
}
function CurveIds([System.Xml.XmlDocument]$d, [string]$parameter) {
    $ids = @()
    foreach ($c in $d.SelectNodes('/objects/object[@class="AutomationCurve"]')) {
        if ((Destinations $c 'parameter') -contains $parameter) { $ids += $c.GetAttribute('id') }
    }
    return @($ids)
}
function CheckCurveCoordinates([System.Xml.XmlDocument]$refDoc, [System.Xml.XmlDocument]$testDoc) {
    $refObjects = Objects $refDoc
    $testObjects = Objects $testDoc
    $refIds = CurveIds $refDoc $speed
    $testIds = CurveIds $testDoc $speed
    Need ($refIds.Count -eq 312) "V7.5 speed-linked curve count=$($refIds.Count), expected 312."
    Need (@(Compare-Object ($refIds | Sort-Object) ($testIds | Sort-Object)).Count -eq 0) 'V8 Transmission curve ID set differs from V7.5.'
    $owners = @{}
    foreach ($a in $refDoc.SelectNodes('/objects/object[@class="Automator"]')) {
        foreach ($id in (Destinations $a 'automationCurves')) { $owners[$id] = Value $a 'nameOfPropertyBeingAutomated' }
    }
    $vol = 0; $pitch = 0; $points = 0
    foreach ($id in $refIds) {
        $a = $refObjects[$id]; $b = $testObjects[$id]
        Need ($null -ne $b) "V8 Transmission curve missing: $id"
        $ap = Destinations $a 'automationPoints'; $bp = Destinations $b 'automationPoints'
        Need ($ap.Count -eq $bp.Count) "Control-point count changed on $id."
        for ($i=0; $i -lt $ap.Count; $i++) {
            Need ((Value $refObjects[$ap[$i]] 'position') -eq (Value $testObjects[$bp[$i]] 'position')) "X coordinate changed: $id/$i"
            Need ((Value $refObjects[$ap[$i]] 'value') -eq (Value $testObjects[$bp[$i]] 'value')) "Y value changed: $id/$i"
            $points++
        }
        if ($owners[$id] -eq 'volume') { $vol++ }
        elseif ($owners[$id] -eq 'pitch') { $pitch++ }
    }
    Need ($vol -eq 162 -and $pitch -eq 150) "Unexpected V7.5 curve inventory: volume=$vol pitch=$pitch."
    return [pscustomobject]@{curves=$refIds.Count;volume_curves=$vol;pitch_curves=$pitch;control_points=$points}
}
function DiagnosticLines([string]$path) {
    return @(Get-Content -LiteralPath $path | Where-Object { $_ -match '^\s*(ERROR|warn)\b' } | ForEach-Object { $_.Trim() } | Sort-Object)
}

Write-Output 'PREFLIGHT'
foreach ($p in @($base,$v75,$basePkg,$ace,$verifier)) { Need (Test-Path -LiteralPath $p) "Input missing: $p" }
foreach ($p in @($preview,$fmodOut,$roundtrip,$bankStage,$bankPkg,$decompile,$archive)) {
    Need (-not (Test-Path -LiteralPath $p)) "Output already exists; refusing overwrite: $p"
}
$baseHash = Hash $basePkg
Need ($baseHash -eq $expectedBaseHash) "V7.7 preview hash mismatch: $baseHash"
$basePayload = Join-Path $base '_package_payload'
$basePayloadMap = Map $basePayload
$baseAssetMap = Map (Join-Path $base 'assets')
$baseMetadataMap = Map (Join-Path $base 'metadata')
Need ($basePayloadMap.Count -eq 516) "V7.7 payload count=$($basePayloadMap.Count), expected 516."
Need ($baseAssetMap.Count -eq 688) "V7.7 source asset count=$($baseAssetMap.Count), expected 688."
$baseExtHash = Hash (Join-Path $base $ext)
$baseIntHash = Hash (Join-Path $base $int)
$baseTxHash = Hash (Join-Path $base $tx)
$baseGearHash = Hash (Join-Path $base $gear)
$basePresetHash = Hash (Join-Path $base $preset)
$v75TxHash = Hash (Join-Path $v75 $tx)
Write-Output "BASE V7.7 SHA256=$baseHash PAYLOAD=516 ASSETS=$($baseAssetMap.Count)"

Write-Output 'VERIFY V7.7 INPUT PACKAGE ROUNDTRIP'
if (-not (Test-Path -LiteralPath $baseUnpack)) {
    & $ace unpack $basePkg $baseUnpack *> (Join-Path $work 'v8_baseline_unpack.log')
    Need ($LASTEXITCODE -eq 0) "V7.7 baseline unpack failed: $LASTEXITCODE"
} else {
    Write-Output 'Reusing the verified baseline unpack from the previous interrupted run.'
}
$baseRoundMap = Map $baseUnpack
$baseMiss = @($basePayloadMap.Keys | Where-Object { -not $baseRoundMap.ContainsKey($_) })
$baseExtra = @($baseRoundMap.Keys | Where-Object { -not $basePayloadMap.ContainsKey($_) })
$baseDiff = @($basePayloadMap.Keys | Where-Object { $baseRoundMap.ContainsKey($_) -and $basePayloadMap[$_] -ne $baseRoundMap[$_] })
Need ($baseRoundMap.Count -eq 516 -and $baseMiss.Count -eq 0 -and $baseExtra.Count -eq 0 -and $baseDiff.Count -eq 0) 'V7.7 project payload does not match its Preview.'

Write-Output 'CREATE V8 WORKING PROJECT FROM V7.7 MAIN BRANCH'
if (-not (Test-Path -LiteralPath $target)) {
    New-Item -ItemType Directory -Path $target | Out-Null
    foreach ($name in @('assets','metadata','_bank','_package_payload')) {
        Copy-Item -LiteralPath (Join-Path $base $name) -Destination $target -Recurse
    }
    Copy-Item -LiteralPath (Join-Path $base 'master_bank.fspro') -Destination $target
} else {
    Need ((Map (Join-Path $target 'assets')).Count -eq 688) 'Existing partial V8 target has incomplete assets.'
    Need ((Hash (Join-Path $target $ext)) -eq $baseExtHash) 'Existing partial V8 target EXT differs from V7.7.'
    Need ((Hash (Join-Path $target $int)) -eq $baseIntHash) 'Existing partial V8 target INT differs from V7.7.'
    Need ((Hash (Join-Path $target $preset)) -eq $basePresetHash) 'Existing partial V8 target preset differs from V7.7.'
    Write-Output 'Resuming the V8 project copied during the previous interrupted run.'
}
$payload = Join-Path $target '_package_payload'
$payloadBank = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
$stringsBank = Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
Need ((Map $payload).Count -eq 516) 'V7.7 payload copy incomplete.'

Write-Output 'TRANSMISSION: V7.5 Event XML with MixerInput -0.3 dB'
Copy-Item -LiteralPath (Join-Path $v75 $tx) -Destination (Join-Path $target $tx)
$txPath = Join-Path $target $tx
$txDoc = Xml $txPath
$txObjects = Objects $txDoc
Need ($txObjects.ContainsKey($txMixer)) 'Transmission MixerInput object missing.'
SetValue $txObjects[$txMixer] 'volume' '-0.3'
SaveXml $txDoc $txPath
$txDoc = Xml $txPath
$txObjects = Objects $txDoc
$presetDoc = Xml (Join-Path $target $preset)
$presetObjects = Objects $presetDoc
$speedParameter = $presetObjects[$speed]
Need ((Value $speedParameter 'minimum') -eq '110' -and (Value $speedParameter 'maximum') -eq '410' -and (Value $speedParameter 'initialValue') -eq '150') 'drivetrain_speed preset must be 110..410, initial 150.'
$coordinateGate = CheckCurveCoordinates (Xml (Join-Path $v75 $tx)) $txDoc
Need ((Value $txObjects[$txMixer] 'volume') -eq '-0.3') 'Transmission MixerInput is not -0.3 dB.'
$leakPoints = @()
foreach ($pointId in (Destinations $txObjects[$leakCurve] 'automationPoints')) {
    $point = $txObjects[$pointId]
    $leakPoints += [pscustomobject]@{x=[double](Value $point 'position');y=[double](Value $point 'value')}
}
$leakPoints = @($leakPoints | Sort-Object x)
Need ($leakPoints.Count -eq 2 -and $leakPoints[0].x -eq 110 -and $leakPoints[0].y -eq -80 -and $leakPoints[1].x -eq 125 -and $leakPoints[1].y -eq 0) 'Leak automation must be 110:-80 dB to 125:0 dB.'
Write-Output "TRANSMISSION_SOURCE=PASS CURVES=$($coordinateGate.curves) POINTS=$($coordinateGate.control_points) VOLUME=$($coordinateGate.volume_curves) PITCH=$($coordinateGate.pitch_curves) LEAK=110:-80_TO_125:0 MIXER=-0.3 PRESET=110..410/150"

Write-Output 'GEARBOX: remove speed conditions and proxy; retain V7.7 spatialiser and MultiSound configuration'
$gearPath = Join-Path $target $gear
$gearDoc = Xml $gearPath
$gearObjects = Objects $gearDoc
$gearEvent = $gearDoc.SelectSingleNode('/objects/object[@class="Event"]')
Need ($null -ne $gearEvent) 'Gearbox Event root missing.'
$parameterRelation = $gearEvent.SelectSingleNode("relationship[@name='parameters']")
Need ($null -ne $parameterRelation) 'Gearbox Event parameters relation missing.'
$speedProxyNode = $gearObjects[$speedProxy]
 $conditionCountBefore = @($gearDoc.SelectNodes('/objects/object[@class="ParameterCondition"]')).Count
 $triggerRelationCountBefore = @($gearDoc.SelectNodes('/objects/object/relationship[@name="triggerConditions"]')).Count
if ($conditionCountBefore -eq 0 -and $triggerRelationCountBefore -eq 0 -and $null -eq $speedProxyNode) {
    Write-Output 'Gearbox was already changed during the previous interrupted run; validating existing unconditional state.'
} else {
    Need ($conditionCountBefore -eq 2 -and $triggerRelationCountBefore -eq 2) "Unexpected pre-edit Gearbox condition inventory: conditions=$conditionCountBefore triggerRelations=$triggerRelationCountBefore"
    Need ($null -ne $speedProxyNode -and $speedProxyNode.GetAttribute('class') -eq 'ParameterProxy') 'Gearbox drivetrain_speed proxy missing.'
    $speedPresetLinks = Destinations $speedProxyNode 'preset'
    Need ($speedPresetLinks.Count -eq 1 -and $speedPresetLinks[0] -eq '{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}') 'Gearbox speed proxy preset relation changed.'
    foreach ($id in @($gearUp,$gearDown)) {
        $multi = $gearObjects[$id]
        Need ($null -ne $multi -and $multi.GetAttribute('class') -eq 'MultiSound') "Gearbox MultiSound missing: $id"
        $trigger = Destinations $multi 'triggerConditions'
        $expectedTrigger = if ($id -eq $gearUp) { $conditions[0] } else { $conditions[1] }
        Need ($trigger.Count -eq 1 -and $trigger[0] -eq $expectedTrigger) "Unexpected trigger condition on $id (actual=$($trigger -join ',') expected=$expectedTrigger)"
        Need ((Destinations $multi 'sounds').Count -eq 4 -and (Value $multi 'volume') -eq '3') "MultiSound sources/gain differ on $id"
        $rel = $multi.SelectSingleNode("relationship[@name='triggerConditions']")
        [void]$multi.RemoveChild($rel)
    }
    foreach ($id in $conditions) {
        $condition = $gearObjects[$id]
        Need ($null -ne $condition -and $condition.GetAttribute('class') -eq 'ParameterCondition') "Speed condition missing: $id"
        $conditionParameters = Destinations $condition 'parameter'
        Need ((Value $condition 'minimum') -eq '0' -and (Value $condition 'maximum') -eq '5' -and $conditionParameters.Count -eq 1 -and $conditionParameters[0] -eq $speed) "Speed condition values differ: $id"
        [void]$condition.ParentNode.RemoveChild($condition)
    }
    $speedLink = @($parameterRelation.SelectNodes('destination') | Where-Object { $_.InnerText.Trim() -eq $speedProxy } | Select-Object -First 1)
    Need ($speedLink.Count -eq 1) 'Gearbox Event speed proxy link missing.'
    [void]$parameterRelation.RemoveChild($speedLink[0])
    [void]$speedProxyNode.ParentNode.RemoveChild($speedProxyNode)
    SaveXml $gearDoc $gearPath
}
$gearDoc = Xml $gearPath
$gearObjects = Objects $gearDoc
Need (@($gearDoc.SelectNodes('/objects/object[@class="ParameterCondition"]')).Count -eq 0) 'Gearbox ParameterCondition was not fully removed.'
Need (@($gearDoc.SelectNodes('/objects/object/relationship[@name="triggerConditions"]')).Count -eq 0) 'Gearbox triggerConditions still exist.'
Need (@($gearDoc.SelectNodes('/objects/object[@class="ParameterProxy"]')).Count -eq 2) 'Gearbox must retain only gear_up and gear_dn proxies.'
$gearEvent = $gearDoc.SelectSingleNode('/objects/object[@class="Event"]')
$remaining = Destinations $gearEvent 'parameters'
Need ($remaining.Count -eq 2 -and @($remaining | Where-Object { $_ -eq $gearUpProxy }).Count -eq 1 -and @($remaining | Where-Object { $_ -eq $gearDownProxy }).Count -eq 1) 'Gearbox Event must link only gear_up and gear_dn.'
foreach ($id in @($gearUp,$gearDown)) {
    $multi = $gearObjects[$id]
    Need ((Destinations $multi 'triggerConditions').Count -eq 0 -and (Destinations $multi 'sounds').Count -eq 4 -and (Value $multi 'volume') -eq '3') "Gearbox MultiSound remains conditional or was altered: $id"
}
$spatialisers = @($gearDoc.SelectNodes('/objects/object[@class="SpatialiserEffect"]'))
Need ($spatialisers.Count -eq 1 -and $spatialisers[0].GetAttribute('id') -eq $spatialiser) 'V7.7 Spatialiser missing.'
$expectedSpatial = @{stereoPosition='0';surroundPanDirection='0';surroundPanExtent='360';surroundPanRotation='0';userLFELevel='-3';stereoSeparation='60';stereoAxis='0';minimumDistance='5';maximumDistance='30';soundSize='2';minimumExtent='40';stereoToSurroundUserPanMode='1';distanceRolloffType='3';extentMode='1';LFEUpmixEnabled='true';overrideRange='false'}
foreach ($name in $expectedSpatial.Keys) { Need ((Value $spatialisers[0] $name).ToLowerInvariant() -eq $expectedSpatial[$name].ToLowerInvariant()) "Spatialiser property changed: $name" }
$master = $gearDoc.SelectSingleNode('/objects/object[@class="EventMixerMaster"]')
$chains = Destinations $master 'effectChain'
Need ($chains.Count -eq 1) 'Gearbox master effect chain missing.'
$effects = Destinations $gearObjects[$chains[0]] 'effects'
Need (@($effects | Where-Object { $_ -eq $spatialiser }).Count -eq 1 -and $effects.Count -ge 2) 'Spatialiser detached from Gearbox master chain.'
Need ($gearObjects[$effects[-1]].GetAttribute('class') -eq 'MixerBusFader') 'Gearbox master fader order changed.'
Write-Output 'GEARBOX_SOURCE=PASS CONDITIONS=0 TRIGGER_CONDITIONS=0 PROXIES=2 MULTISOUNDS=2 SOUNDS_EACH=4 GAIN=+3DB SPATIALISER=KEPT'

Write-Output 'SOURCE FILE PRESERVATION'
$targetAssetMap = Map (Join-Path $target 'assets')
Need ($targetAssetMap.Count -eq $baseAssetMap.Count) 'V8 source asset count changed.'
foreach ($k in $baseAssetMap.Keys) { Need ($targetAssetMap.ContainsKey($k) -and $targetAssetMap[$k] -eq $baseAssetMap[$k]) "Source asset changed: $k" }
$targetMetadataMap = Map (Join-Path $target 'metadata')
$metaChanged = @()
foreach ($k in $baseMetadataMap.Keys) {
    Need ($targetMetadataMap.ContainsKey($k)) "Source metadata missing: $k"
    if ($targetMetadataMap[$k] -ne $baseMetadataMap[$k]) { $metaChanged += $k }
}
$metaAdded = @($targetMetadataMap.Keys | Where-Object { -not $baseMetadataMap.ContainsKey($_) })
Need ($metaAdded.Count -eq 0) 'Unexpected metadata files added.'
$expectedSourceMetadataChanges = @($tx.Substring(9),$gear.Substring(9))
Need ($metaChanged.Count -eq 2 -and @($metaChanged | Where-Object { $expectedSourceMetadataChanges -notcontains $_ }).Count -eq 0) "Unexpected metadata changes: $($metaChanged -join ', ')"
Need ((Hash (Join-Path $target $ext)) -eq $baseExtHash) 'V7.7 engine_ext changed.'
Need ((Hash (Join-Path $target $int)) -eq $baseIntHash) 'V7.7 engine_int changed.'
Need ((Hash (Join-Path $target $preset)) -eq $basePresetHash) 'V7.7 drivetrain_speed ParameterPreset changed.'
Write-Output "SOURCE_PRESERVATION=PASS ASSETS=$($targetAssetMap.Count) META_CHANGED=$($metaChanged.Count) EXT=$baseExtHash INT=$baseIntHash"

Write-Output 'BUILD FMOD BANK WITH ACECONV BANK VORBIS QUALITY 0.8'
New-Item -ItemType Directory -Path $fmodOut | Out-Null
$hadVorbis = Test-Path Env:ACECONV_BANK_VORBIS
$oldVorbis = $env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS = '0.8'
try {
    & $ace fmodbank $target $fmodOut *> (Join-Path $target 'fmodbank_build.log')
    $fmodCode = $LASTEXITCODE
}
finally {
    if ($hadVorbis) { $env:ACECONV_BANK_VORBIS = $oldVorbis }
    else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
Need ($fmodCode -eq 0) "aceconv fmodbank failed: $fmodCode"
$builtBank = Get-ChildItem -LiteralPath $fmodOut -File -Recurse | Where-Object { $_.Name -eq 'master_bank_template.bank' } | Select-Object -First 1
Need ($null -ne $builtBank -and $builtBank.Length -gt 0) 'master_bank_template.bank was not produced.'
Copy-Item -LiteralPath $builtBank.FullName -Destination (Join-Path $target '_bank\master_bank_template.bank') -Force
Copy-Item -LiteralPath $builtBank.FullName -Destination $payloadBank -Force
$stringsHash = Hash $stringsBank
Need ($stringsHash -eq $basePayloadMap['content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank']) 'strings.bank changed.'
$payloadMap = Map $payload
Need ($payloadMap.Count -eq 516) "V8 payload count=$($payloadMap.Count)."
$payloadDiff = @()
foreach ($k in $basePayloadMap.Keys) {
    Need ($payloadMap.ContainsKey($k)) "Payload file missing: $k"
    if ($payloadMap[$k] -ne $basePayloadMap[$k]) { $payloadDiff += $k }
}
$payloadAdded = @($payloadMap.Keys | Where-Object { -not $basePayloadMap.ContainsKey($_) })
Need ($payloadAdded.Count -eq 0 -and $payloadDiff.Count -eq 1 -and $payloadDiff[0] -eq 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank') "Unexpected payload difference: $($payloadDiff -join ', ')"
$payloadHashes = @()
foreach ($f in Get-ChildItem -LiteralPath $payload -File -Recurse | Sort-Object FullName) {
    $r = $f.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\')
    $payloadHashes += [pscustomobject]@{file=$r;bytes=$f.Length;sha256=(Hash $f.FullName)}
}
$payloadHashes | Export-Csv (Join-Path $target 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8

Write-Output 'CREATE V8 PREVIEW'
$hadVorbis = Test-Path Env:ACECONV_BANK_VORBIS
$oldVorbis = $env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS = '0.8'
try {
    & $ace pack $payload $preview *> (Join-Path $target 'pack.log')
    $packCode = $LASTEXITCODE
}
finally {
    if ($hadVorbis) { $env:ACECONV_BANK_VORBIS = $oldVorbis }
    else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
Need ($packCode -eq 0 -and (Test-Path -LiteralPath $preview)) "aceconv pack failed: $packCode"
$packageHash = Hash $preview
$packageBytes = (Get-Item -LiteralPath $preview).Length

Write-Output 'CHECK-CAR BASELINE COMPARISON'
$baseCheck = Join-Path $target 'check-car_baseline_v7_7.txt'
$v8Check = Join-Path $target 'check-car_v8.txt'
& $ace check-car $basePkg *> $baseCheck
$baseCheckCode = $LASTEXITCODE
& $ace check-car $preview *> $v8Check
$v8CheckCode = $LASTEXITCODE
$baseDiag = DiagnosticLines $baseCheck
$v8Diag = DiagnosticLines $v8Check
$diagDiff = @(Compare-Object $baseDiag $v8Diag -CaseSensitive)
$baseErrors = @($baseDiag | Where-Object { $_ -match '^ERROR\b' }).Count
$baseWarnings = @($baseDiag | Where-Object { $_ -match '^warn\b' }).Count
$v8Errors = @($v8Diag | Where-Object { $_ -match '^ERROR\b' }).Count
$v8Warnings = @($v8Diag | Where-Object { $_ -match '^warn\b' }).Count
if ($diagDiff.Count -eq 0) { 'No diagnostic differences from V7.7.' | Set-Content (Join-Path $target 'check-car_diff.txt') -Encoding UTF8 }
else { $diagDiff | Format-Table | Out-String | Set-Content (Join-Path $target 'check-car_diff.txt') -Encoding UTF8 }
Need ($baseCheckCode -eq $v8CheckCode -and $diagDiff.Count -eq 0) "check-car differs: baseline $baseErrors/$baseWarnings exit $baseCheckCode; V8 $v8Errors/$v8Warnings exit $v8CheckCode; diff=$($diagDiff.Count)"

Write-Output 'FULL PACKAGE ROUNDTRIP'
& $ace unpack $preview $roundtrip *> (Join-Path $target 'unpack.log')
Need ($LASTEXITCODE -eq 0) "V8 aceconv unpack failed: $LASTEXITCODE"
$roundMap = Map $roundtrip
$missing = @($payloadMap.Keys | Where-Object { -not $roundMap.ContainsKey($_) })
$extra = @($roundMap.Keys | Where-Object { -not $payloadMap.ContainsKey($_) })
$mismatch = @($payloadMap.Keys | Where-Object { $roundMap.ContainsKey($_) -and $payloadMap[$_] -ne $roundMap[$_] })
Need ($roundMap.Count -eq 516 -and $missing.Count -eq 0 -and $extra.Count -eq 0 -and $mismatch.Count -eq 0) "V8 roundtrip failed: files=$($roundMap.Count) missing=$($missing.Count) extra=$($extra.Count) mismatch=$($mismatch.Count)"
[ordered]@{result='PASS';package=$preview;package_sha256=$packageHash;files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;aceconv_bank_vorbis='0.8'} | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $target 'roundtrip_report.json') -Encoding UTF8

Write-Output 'INDEPENDENT BANK PACK AND DECOMPILE'
New-Item -ItemType Directory -Path (Join-Path $bankStage 'content\sfx') -Force | Out-Null
Copy-Item -LiteralPath $payloadBank -Destination (Join-Path $bankStage 'content\sfx\master_bank.bank')
Copy-Item -LiteralPath $stringsBank -Destination (Join-Path $bankStage 'content\sfx\master_bank.strings.bank')
& $ace pack $bankStage $bankPkg *> (Join-Path $target 'bank_only_pack.log')
Need ($LASTEXITCODE -eq 0) "Bank-only package creation failed: $LASTEXITCODE"
& $ace fmod-decompile $bankPkg 'master_bank' $decompile *> (Join-Path $target 'bank_decompile.log')
Need ($LASTEXITCODE -eq 0) "Independent FMOD decompile failed: $LASTEXITCODE"
$compiledTx = Join-Path $decompile $tx
$compiledGear = Join-Path $decompile $gear
$compiledPreset = Join-Path $decompile $preset
$compiledExt = Join-Path $decompile $ext
$compiledInt = Join-Path $decompile $int
foreach ($p in @($compiledTx,$compiledGear,$compiledPreset,$compiledExt,$compiledInt)) { Need (Test-Path -LiteralPath $p) "Compiled metadata missing: $p" }

Write-Output 'VERIFY COMPILED TRANSMISSION'
$compiledTxDoc = Xml $compiledTx
$compiledTxObjects = Objects $compiledTxDoc
$compiledPresetObjects = Objects (Xml $compiledPreset)
$compiledSpeed = $compiledPresetObjects[$speed]
Need ((Value $compiledSpeed 'minimum') -eq '110' -and (Value $compiledSpeed 'maximum') -eq '410' -and (Value $compiledSpeed 'initialValue') -eq '150') 'Compiled drivetrain_speed preset mismatch.'
$compiledCoordinateGate = CheckCurveCoordinates (Xml (Join-Path $v75 $tx)) $compiledTxDoc
Need ((Value $compiledTxObjects[$txMixer] 'volume') -eq '-0.3') 'Compiled Transmission MixerInput mismatch.'
$compiledLeak = @()
foreach ($pointId in (Destinations $compiledTxObjects[$leakCurve] 'automationPoints')) {
    $point = $compiledTxObjects[$pointId]
    $compiledLeak += [pscustomobject]@{x=[double](Value $point 'position');y=[double](Value $point 'value')}
}
$compiledLeak = @($compiledLeak | Sort-Object x)
Need ($compiledLeak.Count -eq 2 -and $compiledLeak[0].x -eq 110 -and $compiledLeak[0].y -eq -80 -and $compiledLeak[1].x -eq 125 -and $compiledLeak[1].y -eq 0) 'Compiled leak automation mismatch.'
Write-Output "COMPILED_TRANSMISSION=PASS CURVES=$($compiledCoordinateGate.curves) POINTS=$($compiledCoordinateGate.control_points) PRESET=110..410 MIXER=-0.3 LEAK=110:-80_TO_125:0"

Write-Output 'VERIFY COMPILED GEARBOX METADATA AND BANK SHUFFLE BINARY'
$gearLog = Join-Path $target 'gearbox_bank_verification.log'
& python $verifier $payloadBank $compiledGear $gearUp $gearDown $gearUpProxy $gearDownProxy $speedProxy $spatialiser *> $gearLog
Need ($LASTEXITCODE -eq 0) "Compiled Gearbox verifier failed: $LASTEXITCODE. See $gearLog"
$gearReport = Get-Content -LiteralPath $gearLog -Raw | ConvertFrom-Json
Need ($gearReport.result -eq 'PASS') 'Compiled Gearbox verifier did not return PASS.'
Write-Output 'COMPILED_GEARBOX=PASS CONDITIONS=0 SHUFFLE=2 MAX_PLAYBACK=1 WEIGHTS=25X4 GAIN=+3DB SPATIALISER=KEPT'

Write-Output 'VERIFY EXT/INT AND DECODED AUDIO PRESERVATION'
$oldDecompile = Join-Path $work 'v7_7_bank_decompiled'
foreach ($p in @((Join-Path $oldDecompile $ext),(Join-Path $oldDecompile $int),(Join-Path $oldDecompile 'assets\master_bank'))) { Need (Test-Path -LiteralPath $p) "V7.7 compiled comparison missing: $p" }
$compiledExtHash = Hash $compiledExt
$compiledIntHash = Hash $compiledInt
Need ($compiledExtHash -eq (Hash (Join-Path $oldDecompile $ext))) 'Compiled engine_ext differs from V7.7.'
Need ($compiledIntHash -eq (Hash (Join-Path $oldDecompile $int))) 'Compiled engine_int differs from V7.7.'
$oldMeta = Map (Join-Path $oldDecompile 'metadata')
$newMeta = Map (Join-Path $decompile 'metadata')
$compiledMetaDiff = @()
foreach ($k in $oldMeta.Keys) {
    Need ($newMeta.ContainsKey($k)) "Compiled metadata missing: $k"
    if ($oldMeta[$k] -ne $newMeta[$k]) { $compiledMetaDiff += $k }
}
Need (@($newMeta.Keys | Where-Object { -not $oldMeta.ContainsKey($_) }).Count -eq 0) 'V8 compiled metadata contains extra files.'
Need ($compiledMetaDiff.Count -eq 2 -and @($compiledMetaDiff | Where-Object { $_ -notin @('Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml','Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml') }).Count -eq 0) "Unexpected compiled metadata diff: $($compiledMetaDiff -join ', ')"
$metaRows = @()
foreach ($k in $oldMeta.Keys | Sort-Object) {
    $same = $oldMeta[$k] -eq $newMeta[$k]
    $metaRows += [pscustomobject]@{file=$k;v7_7_sha256=$oldMeta[$k];v8_sha256=$newMeta[$k];result=$(if ($same) {'IDENTICAL'} else {'EXPECTED_CHANGE'})}
}
$metaRows | Export-Csv (Join-Path $target 'compiled_metadata_diff.csv') -NoTypeInformation -Encoding UTF8
$oldPcm = Map (Join-Path $oldDecompile 'assets\master_bank')
$newPcm = Map (Join-Path $decompile 'assets\master_bank')
Need ($oldPcm.Count -eq $newPcm.Count) "Decoded PCM count differs: $($oldPcm.Count) vs $($newPcm.Count)"
$pcmDiff = @(); $pcmRows = @()
foreach ($k in $oldPcm.Keys | Sort-Object) {
    Need ($newPcm.ContainsKey($k)) "Decoded PCM missing: $k"
    $same = $oldPcm[$k] -eq $newPcm[$k]
    if (-not $same) { $pcmDiff += $k }
    $pcmRows += [pscustomobject]@{file=$k;v7_7_sha256=$oldPcm[$k];v8_sha256=$newPcm[$k];result=$(if ($same) {'IDENTICAL'} else {'DIFFERENT'})}
}
Need ($pcmDiff.Count -eq 0) "Decoded PCM changed: $($pcmDiff -join ', ')"
$pcmRows | Export-Csv (Join-Path $target 'compiled_pcm_hashes.csv') -NoTypeInformation -Encoding UTF8
Write-Output "COMPILED_PRESERVATION=PASS EXT=$compiledExtHash INT=$compiledIntHash METADATA_DIFF=$($compiledMetaDiff.Count) PCM=$($oldPcm.Count)/0"

Write-Output 'WRITE REPORTS'
$bankHash = Hash $payloadBank
$stringsHash = Hash $stringsBank
$manifest = [ordered]@{
    version='V8';base_version='V7.7';transmission_reference='V7.5';built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
    build_tool=$ace;aceconv_bank_vorbis='0.8';base_preview_sha256=$baseHash
    transmission=[ordered]@{preset_minimum=110;preset_maximum=410;initial_value=150;curves=$coordinateGate.curves;volume_curves=$coordinateGate.volume_curves;pitch_curves=$coordinateGate.pitch_curves;control_points=$coordinateGate.control_points;coordinates_identical_to_v7_5=$true;leak='110:-80 dB to 125:0 dB';mixer_input_db=-0.3;compiled_gate='PASS'}
    gearbox=[ordered]@{speed_conditions=0;speed_proxy_removed=$true;multisounds=2;sounds_each=4;shuffle_mode=2;max_playback_count=1;weights_per_sound=@(25,25,25,25);parent_volume_db=3;spatialiser_preserved=$true;compiled_gate='PASS'}
    preserved=[ordered]@{engine_ext_source_sha256=$baseExtHash;engine_int_source_sha256=$baseIntHash;engine_ext_compiled_sha256=$compiledExtHash;engine_int_compiled_sha256=$compiledIntHash;source_assets=$targetAssetMap.Count;decoded_pcm_files=$oldPcm.Count;decoded_pcm_differences=0}
    payload=[ordered]@{files=$payloadMap.Count;changed_vs_v7_7=$payloadDiff;bank_sha256=$bankHash;strings_bank_sha256=$stringsHash;strings_bank_unchanged=$true}
    check_car=[ordered]@{baseline_exit=$baseCheckCode;v8_exit=$v8CheckCode;baseline_errors=$baseErrors;baseline_warnings=$baseWarnings;v8_errors=$v8Errors;v8_warnings=$v8Warnings;diagnostic_differences=$diagDiff.Count;result='PASS'}
    roundtrip=[ordered]@{files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;result='PASS'}
    compiled_bank=[ordered]@{independent_decompile='PASS';transmission='PASS';gearbox='PASS';ext_unchanged='PASS';int_unchanged='PASS';pcm='PASS';compiled_metadata_changes=$compiledMetaDiff}
    package=[ordered]@{path=$preview;bytes=$packageBytes;sha256=$packageHash};installed=$false;runtime_auditioned=$false
}
$manifest | ConvertTo-Json -Depth 24 | Set-Content (Join-Path $target 'V8_manifest.json') -Encoding UTF8
$report = New-Object 'System.Collections.Generic.List[string]'
$report.Add('# Ferrari SF-25 Sound Edition V8 驗證報告')
$report.Add('')
$report.Add(('日期：{0}（Asia/Taipei）' -f (Get-Date).ToString('yyyy-MM-dd')))
$report.Add('基底：V7.7 主專案；Transmission Event 完整回復 V7.5。')
$report.Add('建置：ACECM aceconv；ACECONV_BANK_VORBIS=0.8。')
$report.Add('')
$report.Add('## Transmission')
$report.Add('')
$report.Add('- drivetrain_speed：110..410，initial 150。')
$report.Add(('- {0} 條速度曲線（volume {1}、pitch {2}），共 {3} 個控制點，逐點與 V7.5 相同。' -f $coordinateGate.curves,$coordinateGate.volume_curves,$coordinateGate.pitch_curves,$coordinateGate.control_points))
$report.Add('- Leak automation：110:-80 dB → 125:0 dB；低於 110 時參數會 clamp 至 minimum 110。')
$report.Add('- MixerInput：-0.3 dB。')
$report.Add('')
$report.Add('## Gearbox')
$report.Add('')
$report.Add('- 移除 drivetrain_speed ParameterProxy、兩條 ParameterCondition 及兩個 MultiSound 的 triggerConditions。')
$report.Add('- 兩個 MultiSound 無條件播放，各保留四個聲音項目。')
$report.Add('- 編譯 Bank 確認 Shuffle mode=2、max playback count=1、權重 25% × 4、父層增益 +3 dB。')
$report.Add('- 保留 V7.7 Spatialiser 與其原始參數。')
$report.Add('')
$report.Add('## EXT / INT')
$report.Add('')
$report.Add('- engine_ext 與 engine_int 來源 Event SHA-256 均與 V7.7 主分支一致。')
$report.Add(('- 獨立反編譯後 EXT、INT SHA-256 也與 V7.7 相同；解碼 PCM {0} 個檔案全部相同。' -f $oldPcm.Count))
$report.Add(('- V7.7 的 {0} 個來源 assets 全部相同；來源 metadata 僅 Transmission、Gearbox 兩個 Event 改變。' -f $targetAssetMap.Count))
$report.Add('')
$report.Add('## 封裝驗證')
$report.Add('')
$report.Add(('- Preview：{0}' -f $preview))
$report.Add(('- Package：{0} bytes；SHA-256：{1}' -f $packageBytes,$packageHash))
$report.Add(('- check-car：V7.7 {0} errors / {1} warnings；V8 {2} errors / {3} warnings；診斷差異 {4}；exit {5}/{6}。' -f $baseErrors,$baseWarnings,$v8Errors,$v8Warnings,$diagDiff.Count,$baseCheckCode,$v8CheckCode))
$report.Add(('- Roundtrip：{0} 個檔案；missing 0、extra 0、SHA-256 mismatch 0。' -f $roundMap.Count))
$report.Add('- Payload 僅 master_bank.bank 改變；strings.bank SHA-256 不變。')
$report.Add('- 編譯 Bank 已獨立 pack、decompile，Transmission、Gearbox、EXT、INT 與解碼 PCM 均通過。')
$report.Add('- 未安裝；未進行遊戲內播放或聽感測試。')
$report | Set-Content (Join-Path $target 'V8_verified_report_zh-TW.md') -Encoding UTF8

$gate = New-Object 'System.Collections.Generic.List[string]'
$gate.Add('# V8 Gate 表')
$gate.Add('')
$gate.Add('| 項目 | 規則 | 結果 | 判定 |')
$gate.Add('|---|---|---:|---|')
$gate.Add('| Transmission Preset | 110..410 / initial 150 | 110..410 / 150 | PASS |')
$gate.Add(('| Transmission 曲線 | 與 V7.5 原始曲線逐點相同 | {0} 曲線 / {1} 點，差異 0 | PASS |' -f $coordinateGate.curves,$coordinateGate.control_points))
$gate.Add('| Leak automation | 110:-80 dB → 125:0 dB | 110:-80 / 125:0 | PASS |')
$gate.Add('| MixerInput | -0.3 dB | -0.3 dB | PASS |')
$gate.Add('| Gearbox | 無速度條件 | 0 Condition / 0 triggerConditions | PASS |')
$gate.Add('| Gearbox Shuffle | mode 2 / max 1 / 25% × 4 | 編譯 Bank 已驗證 | PASS |')
$gate.Add('| Gearbox 增益 | +3 dB | 編譯 Bank 已驗證 | PASS |')
$gate.Add('| Gearbox Spatialiser | 保留 V7.7 設定 | Metadata / master chain 已驗證 | PASS |')
$gate.Add('| EXT / INT | 與 V7.7 相同 | source + compiled hashes 相同 | PASS |')
$gate.Add(('| 解碼 PCM | 與 V7.7 相同 | {0} files，差異 0 | PASS |' -f $oldPcm.Count))
$gate.Add(('| check-car | 相對 V7.7 無診斷差異 | {0}/{1} vs {2}/{3}，diff {4} | PASS |' -f $baseErrors,$baseWarnings,$v8Errors,$v8Warnings,$diagDiff.Count))
$gate.Add(('| Roundtrip | 516 files，hash 無差異 | {0} / 0 / 0 / 0 | PASS |' -f $roundMap.Count))
$gate.Add('| 安裝 | 不安裝 | false | PASS |')
$gate | Set-Content (Join-Path $target 'V8_gate_table_zh-TW.md') -Encoding UTF8

$buildLog = New-Object 'System.Collections.Generic.List[string]'
$buildLog.Add('Ferrari SF-25 Sound Edition V8 Preview')
$buildLog.Add(('V7.7 Preview SHA-256: {0}' -f $baseHash))
$buildLog.Add(('V7.5 Transmission source SHA-256: {0}' -f $v75TxHash))
$buildLog.Add(('Preview: {0}' -f $preview))
$buildLog.Add(('Package bytes: {0}' -f $packageBytes))
$buildLog.Add(('Package SHA-256: {0}' -f $packageHash))
$buildLog.Add(('Bank SHA-256: {0}' -f $bankHash))
$buildLog.Add(('Strings bank SHA-256: {0}' -f $stringsHash))
$buildLog.Add('Transmission: V7.5 curves restored; preset 110..410; leak 110:-80 to 125:0; MixerInput -0.3 dB.')
$buildLog.Add('Gearbox: unconditional; conditions and speed proxy removed; Shuffle mode 2; max 1; 25 x 4; +3 dB; Spatialiser kept.')
$buildLog.Add('EXT / INT unchanged from V7.7 main project.')
$buildLog.Add(('check-car: {0}/{1} vs {2}/{3}; diff {4}' -f $baseErrors,$baseWarnings,$v8Errors,$v8Warnings,$diagDiff.Count))
$buildLog.Add(('Roundtrip: {0} files; missing 0; extra 0; hash mismatch 0.' -f $roundMap.Count))
$buildLog.Add(('Decoded PCM unchanged: {0}' -f $oldPcm.Count))
$buildLog.Add('Installed: false')
$buildLog.Add('In-game audition: not performed')
$buildLog | Set-Content (Join-Path $target 'build_log.txt') -Encoding UTF8

Write-Output 'ARCHIVE V8'
New-Item -ItemType Directory -Path $archive | Out-Null
$archiveNames = @(
    (Split-Path -Leaf $preview),'master_bank.bank','master_bank.strings.bank',
    'V8_manifest.json','V8_verified_report_zh-TW.md','V8_gate_table_zh-TW.md','build_log.txt',
    'build_sf25_audiofix_v8.ps1','verify_v8_gearbox_bank.py','payload_file_hashes.csv',
    'compiled_metadata_diff.csv','compiled_pcm_hashes.csv','check-car_baseline_v7_7.txt',
    'check-car_v8.txt','check-car_diff.txt','roundtrip_report.json','gearbox_bank_verification.log',
    'fmodbank_build.log','pack.log','unpack.log','bank_only_pack.log','bank_decompile.log'
)
foreach ($name in $archiveNames) {
    $source = if ($name -eq (Split-Path -Leaf $preview)) { $preview }
        elseif ($name -eq 'master_bank.bank') { $payloadBank }
        elseif ($name -eq 'master_bank.strings.bank') { $stringsBank }
        elseif ($name -eq 'build_sf25_audiofix_v8.ps1') { $scriptPath }
        elseif ($name -eq 'verify_v8_gearbox_bank.py') { $verifier }
        else { Join-Path $target $name }
    Need (Test-Path -LiteralPath $source) "Archive input missing: $source"
    Copy-Item -LiteralPath $source -Destination $archive
}
$archiveRows = @()
foreach ($f in Get-ChildItem -LiteralPath $archive -File | Sort-Object Name) {
    $archiveRows += [pscustomobject]@{file=$f.Name;bytes=$f.Length;sha256=(Hash $f.FullName)}
}
[ordered]@{version='V8';base_version='V7.7';archive_path=$archive;created_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK');base_preview_sha256=$baseHash;package_sha256=$packageHash;files=$archiveRows;installed=$false} | ConvertTo-Json -Depth 16 | Set-Content (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$sumLines = @()
foreach ($f in Get-ChildItem -LiteralPath $archive -File | Where-Object { $_.Name -ne 'SHA256SUMS.txt' } | Sort-Object Name) {
    $sumLines += (Hash $f.FullName) + '  ' + $f.Name
}
$sumLines | Set-Content (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII
$sumFailures = @()
foreach ($line in Get-Content -LiteralPath (Join-Path $archive 'SHA256SUMS.txt')) {
    if ($line -match '^([A-Fa-f0-9]{64})  (.+)$') {
        $expected = $Matches[1].ToUpperInvariant()
        $filePath = Join-Path $archive $Matches[2]
        if (-not (Test-Path -LiteralPath $filePath) -or (Hash $filePath) -ne $expected) { $sumFailures += $Matches[2] }
    } else { $sumFailures += 'invalid checksum line' }
}
Need ($sumFailures.Count -eq 0) "V8 archive checksum failure: $($sumFailures -join ', ')"
Need ((Hash $basePkg) -eq $baseHash) 'V7.7 preview changed during this build.'
Need ((Hash (Join-Path $base $tx)) -eq $baseTxHash) 'V7.7 source Transmission file changed.'
Need ((Hash (Join-Path $base $gear)) -eq $baseGearHash) 'V7.7 source Gearbox file changed.'
Need ((Hash (Join-Path $base $ext)) -eq $baseExtHash) 'V7.7 source EXT changed.'
Need ((Hash (Join-Path $base $int)) -eq $baseIntHash) 'V7.7 source INT changed.'
Write-Output '--- V8 BUILD VERIFIED ---'
Write-Output "TRANSMISSION=PASS CURVES=$($coordinateGate.curves) POINTS=$($coordinateGate.control_points) PRESET=110..410/150 MIXER=-0.3 LEAK=110:-80_TO_125:0"
Write-Output 'GEARBOX=PASS CONDITIONS=0 SHUFFLE=2 MAX=1 WEIGHTS=25x4 GAIN=+3DB SPATIALISER=KEPT'
Write-Output "EXT_INT=PASS EXT=$compiledExtHash INT=$compiledIntHash DECODED_PCM=$($oldPcm.Count)/0"
Write-Output "CHECK_CAR=$baseErrors/$baseWarnings VS $v8Errors/$v8Warnings DIFF=$($diagDiff.Count) EXIT=$baseCheckCode/$v8CheckCode"
Write-Output "ROUNDTRIP=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"
Write-Output "PACKAGE=$preview BYTES=$packageBytes SHA256=$packageHash"
Write-Output "ARCHIVE=$archive FILES=$((Get-ChildItem -LiteralPath $archive -File).Count) SUMS=$($sumLines.Count) VERIFIED=PASS"
Write-Output 'INSTALLED=FALSE'
