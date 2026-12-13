$ErrorActionPreference = 'Stop'
$culture = [Globalization.CultureInfo]::InvariantCulture
$work = Join-Path (Get-Location) 'work'
$base = Join-Path $work 'sf25_audiofix_v7_2_project'
$v66 = Join-Path $work 'sf25_audiofix_v6_6_project'
$target = Join-Path $work 'sf25_audiofix_v7_3_project'
$preview = Join-Path $work 'SF25_Experience_audiofix_v7_3_preview.kspkg'
$fmodOut = Join-Path $work 'sf25_audiofix_v7_3_fmodbank'
$roundtrip = Join-Path $work 'sf25_audiofix_v7_3_roundtrip'
$archive = 'D:\SF-25 Experience\versions\V7.3'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$intName = '{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
$txName = '{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$gearName = '{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$intCurveId = '{d5c4630c-c4ce-46df-b0cc-8da8604d1dee}'
$intAutomatorId = '{89aae015-5e6d-4439-bbbe-4a1cb47e74a7}'
$txMixerId = '{a274aa75-9c10-4674-9a36-767c27d86239}'
$gearIds = @('{e1114a56-0671-439c-8db1-255def67f71b}','{2eb71a9c-a5e7-4c60-ac44-39b2ddb5d4d3}')
$basePreview = Join-Path $work 'SF25_Experience_audiofix_v7_2_preview.kspkg'
foreach ($p in @($base,$v66,$ace,$basePreview)) { if (-not (Test-Path -LiteralPath $p)) { throw "Required input missing: $p" } }
foreach ($p in @($target,$preview,$fmodOut,$roundtrip,$archive)) { if (Test-Path -LiteralPath $p) { throw "Refusing to overwrite existing V7.3 output: $p" } }

function Get-Sha([string]$Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
function Get-FileMap([string]$Root) {
  $map=@{}
  foreach ($f in Get-ChildItem -LiteralPath $Root -File -Recurse) {
    $rel=$f.FullName.Substring($Root.TrimEnd('\').Length).TrimStart('\')
    $map[$rel]=Get-Sha $f.FullName
  }
  return ,$map
}
function Get-Map([System.Xml.XmlDocument]$Doc) {
  $map=@{}
  foreach ($o in $Doc.SelectNodes('/objects/object')) { $map[[string]$o.GetAttribute('id')]=$o }
  return ,$map
}
function Get-Val([System.Xml.XmlElement]$Obj,[string]$Name) {
  $n=$Obj.SelectSingleNode("property[@name='$Name']/value")
  if ($null -eq $n) { throw "Missing property $Name on $($Obj.GetAttribute('id'))" }
  return [string]$n.InnerText
}
function Set-Val([System.Xml.XmlElement]$Obj,[string]$Name,[string]$Value) {
  $n=$Obj.SelectSingleNode("property[@name='$Name']/value")
  if ($null -eq $n) { throw "Missing property $Name on $($Obj.GetAttribute('id'))" }
  $n.InnerText=$Value
}
function Load-Doc([string]$Path) {
  $doc=New-Object System.Xml.XmlDocument
  $doc.PreserveWhitespace=$true
  $doc.Load((Resolve-Path -LiteralPath $Path))
  return $doc
}
function Save-Doc([System.Xml.XmlDocument]$Doc,[string]$Path) {
  $s=New-Object System.Xml.XmlWriterSettings
  $s.Encoding=New-Object System.Text.UTF8Encoding($false)
  $s.Indent=$false
  $s.NewLineHandling=[System.Xml.NewLineHandling]::None
  $w=[System.Xml.XmlWriter]::Create($Path,$s)
  try { $Doc.Save($w) } finally { $w.Dispose() }
}
function Get-Rows([System.Xml.XmlElement]$Curve,[hashtable]$Map) {
  $rows=@()
  foreach ($d in $Curve.SelectNodes("relationship[@name='automationPoints']/destination")) {
    $id=[string]$d.InnerText
    $p=$Map[$id]
    if ($null -eq $p) { throw "Missing AutomationPoint $id" }
    $rows+=,[pscustomobject]@{Id=$id;X=[double]::Parse((Get-Val $p 'position'),$culture);Y=[double]::Parse((Get-Val $p 'value'),$culture)}
  }
  return @($rows | Sort-Object X)
}
function Get-Eval([object[]]$Rows,[double]$X) {
  $r=@($Rows | Sort-Object X)
  if ($r.Count -eq 0) { throw 'Empty automation curve.' }
  foreach ($p in $r) { if ([Math]::Abs($p.X-$X) -lt 0.000001) { return [double]$p.Y } }
  if ($X -le $r[0].X) { return [double]$r[0].Y }
  if ($X -ge $r[-1].X) { return [double]$r[-1].Y }
  for ($i=0;$i -lt $r.Count-1;$i++) {
    $a=$r[$i];$b=$r[$i+1]
    if ($a.X -lt $X -and $b.X -gt $X) { $t=($X-$a.X)/($b.X-$a.X);return ([double]$a.Y+(([double]$b.Y-[double]$a.Y)*$t)) }
  }
  throw "Interpolation failed at $X"
}
function Get-SmoothstepDb([double]$Rpm) {
  if ($Rpm -le 4200) { return -5.0 }
  if ($Rpm -ge 5500) { return 0.0 }
  $t=($Rpm-4200.0)/1300.0
  $a=0.2
  if ($t -lt $a) {
    $f=1.25*($t/2.0-$a/(2.0*[Math]::PI)*[Math]::Sin([Math]::PI*$t/$a))
  } elseif ($t -le (1.0-$a)) {
    $f=0.125+1.25*($t-$a)
  } else {
    $u=1.0-$t
    $remaining=1.25*($u/2.0-$a/(2.0*[Math]::PI)*[Math]::Sin([Math]::PI*$u/$a))
    $f=1.0-$remaining
  }
  return (-5.0+5.0*$f)
}
function New-GuidString { return '{'+[guid]::NewGuid().ToString()+'}' }
function New-AutomationPoint([System.Xml.XmlDocument]$Doc,[hashtable]$Map,[double]$X,[double]$Y) {
  $id=New-GuidString
  $p=$Doc.CreateElement('object');$p.SetAttribute('class','AutomationPoint');$p.SetAttribute('id',$id)
  foreach ($pair in @(@('position',$X.ToString('G9',$culture)),@('value',$Y.ToString('G9',$culture)))) {
    $prop=$Doc.CreateElement('property');$prop.SetAttribute('name',[string]$pair[0])
    $val=$Doc.CreateElement('value');$val.InnerText=[string]$pair[1]
    [void]$prop.AppendChild($val);[void]$p.AppendChild($prop)
  }
  [void]$Doc.DocumentElement.AppendChild($p);$Map[$id]=$p
  return $id
}
function Get-ObjectSignature([System.Xml.XmlElement]$Obj,[string[]]$IgnoreProperties=@(),[string[]]$IgnoreRelationships=@()) {
  $parts=@('class='+$Obj.GetAttribute('class'))
  foreach ($p in $Obj.SelectNodes('property')) {
    $name=[string]$p.GetAttribute('name')
    if ($IgnoreProperties -contains $name) { continue }
    $parts+=('P:'+ $name +'='+ $p.InnerText)
  }
  foreach ($r in $Obj.SelectNodes('relationship')) {
    $name=[string]$r.GetAttribute('name')
    if ($IgnoreRelationships -contains $name) { continue }
    $dest=@($r.SelectNodes('destination') | ForEach-Object { [string]$_.InnerText })
    $parts+=('R:'+ $name +'='+ [string]::Join(',', $dest))
  }
  return [string]::Join('|',$parts)
}
function Assert-OnlyObjectPropertyChange([string]$Name,[System.Xml.XmlDocument]$Before,[System.Xml.XmlDocument]$After,[hashtable]$Allowed) {
  $a=Get-Map $Before;$b=Get-Map $After
  if ($a.Count -ne $b.Count) { throw "$Name object count changed: $($a.Count) -> $($b.Count)" }
  foreach ($id in $a.Keys) {
    if (-not $b.ContainsKey($id)) { throw "$Name object disappeared: $id" }
    $ignore=@()
    if ($Allowed.ContainsKey($id)) { $ignore=@($Allowed[$id]) }
    if ((Get-ObjectSignature $a[$id] $ignore) -cne (Get-ObjectSignature $b[$id] $ignore)) { throw "$Name unexpected object mutation: $id" }
  }
}
function Assert-SourceUnchanged([string]$Root,[hashtable]$Snapshot) {
  $errors=@()
  foreach ($rel in $Snapshot.Keys) {
    $path=Join-Path $Root $rel
    if (-not (Test-Path -LiteralPath $path)) { $errors+="missing:$rel";continue }
    $f=Get-Item -LiteralPath $path;$old=$Snapshot[$rel]
    if ($f.Length -ne $old.bytes -or $f.LastWriteTimeUtc.Ticks -ne $old.last_write_ticks -or (Get-Sha $path) -ne $old.sha256) { $errors+="changed:$rel" }
  }
  if ($errors.Count) { throw "V7.2 source mutated: $($errors -join '; ')" }
  return 0
}

Write-Output 'SNAPSHOT: V7.2 source files and timestamps.'
$sourceSnapshot=@{}
foreach ($f in Get-ChildItem -LiteralPath $base -File -Recurse) {
  $rel=$f.FullName.Substring($base.TrimEnd('\').Length).TrimStart('\')
  $sourceSnapshot[$rel]=[pscustomobject]@{bytes=$f.Length;sha256=(Get-Sha $f.FullName);last_write_ticks=$f.LastWriteTimeUtc.Ticks;last_write_time_utc=$f.LastWriteTimeUtc.ToString('o')}
}
$basePackageHash=Get-Sha $basePreview
New-Item -ItemType Directory -Path $target | Out-Null
Get-ChildItem -LiteralPath $base -Force | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force }
$copiedMap=Get-FileMap $target
if ($copiedMap.Count -ne $sourceSnapshot.Count) { throw "V7.2 copy count mismatch: $($copiedMap.Count) vs $($sourceSnapshot.Count)" }
foreach ($rel in $sourceSnapshot.Keys) {
  if ($copiedMap[$rel] -ne $sourceSnapshot[$rel].sha256) { throw "V7.2 copy hash mismatch: $rel" }
}

# A) Replace the INT RPM master volume curve with a bounded-slope smoothstep.
$intPath=Join-Path (Join-Path $target 'metadata\Event') $intName
$intDoc=Load-Doc $intPath
$intMap=Get-Map $intDoc
$curve=$intMap[$intCurveId]
$automator=$intMap[$intAutomatorId]
if ($null -eq $curve -or $curve.GetAttribute('class') -ne 'AutomationCurve') { throw 'INT RPM AutomationCurve missing.' }
if ($null -eq $automator -or $automator.GetAttribute('class') -ne 'Automator') { throw 'INT master volume Automator missing.' }
if ((Get-Val $automator 'nameOfPropertyBeingAutomated') -ne 'volume') { throw 'INT target automator is not volume.' }
$oldIntRows=Get-Rows $curve $intMap
if ($oldIntRows.Count -ne 5) { throw "Unexpected V7.2 INT point count: $($oldIntRows.Count)" }
$expectedOldPositions=@(0,100,300,4200,4700)
for ($i=0;$i -lt $expectedOldPositions.Count;$i++) {
  if ([Math]::Abs($oldIntRows[$i].X-[double]$expectedOldPositions[$i]) -gt 0.000001) { throw "Unexpected V7.2 INT anchor at index $($i): $($oldIntRows[$i].X)" }
}
$oldIdByPosition=@{}
foreach ($row in $oldIntRows) { $oldIdByPosition[[string]([int]$row.X)]=$row.Id }
$newIds=@($oldIdByPosition['0'],$oldIdByPosition['100'],$oldIdByPosition['300'])
$curvePointRel=$curve.SelectSingleNode("relationship[@name='automationPoints']")
if ($null -eq $curvePointRel) { throw 'INT curve automationPoints relationship missing.' }
for ($rpm=4200;$rpm -le 5500;$rpm+=25) {
  $y=[Math]::Round((Get-SmoothstepDb $rpm),9)
  $id=$oldIdByPosition[[string]$rpm]
  if ($null -eq $id) {
    $id=New-AutomationPoint $intDoc $intMap ([double]$rpm) $y
  } else {
    $point=$intMap[$id]
    Set-Val $point 'position' ([double]$rpm).ToString('G9',$culture)
    Set-Val $point 'value' $y.ToString('G9',$culture)
  }
  $newIds+=$id
}
while ($curvePointRel.HasChildNodes) { [void]$curvePointRel.RemoveChild($curvePointRel.FirstChild) }
foreach ($id in $newIds) {
  $d=$intDoc.CreateElement('destination');$d.InnerText=$id
  [void]$curvePointRel.AppendChild($d)
}
$intRows=Get-Rows $curve $intMap
if ($intRows.Count -ne 56 -or [Math]::Abs($intRows[3].X-4200) -gt 0.001 -or [Math]::Abs($intRows[-1].X-5500) -gt 0.001) { throw "INT curve shape mismatch: points=$($intRows.Count)" }
if ([Math]::Abs($intRows[3].Y+5.0) -gt 0.000001 -or [Math]::Abs($intRows[-1].Y) -gt 0.000001) { throw 'INT curve endpoints are not -5 dB / 0 dB.' }
Save-Doc $intDoc $intPath

# Differential gate against the V6.6 event curve every 100 RPM, 0..15000.
$v66IntPath=Join-Path (Join-Path $v66 'metadata\Event') $intName
$v66Doc=Load-Doc $v66IntPath
$v66Map=Get-Map $v66Doc
$v66Curve=$v66Map[$intCurveId]
if ($null -eq $v66Curve) { throw 'V6.6 INT reference curve missing.' }
$v66Rows=Get-Rows $v66Curve $v66Map
$intGate=@();$previousDiff=$null;$maxAbsStep=0.0;$gateFailures=0
for ($rpm=0;$rpm -le 15000;$rpm+=100) {
  $oldValue=Get-Eval $v66Rows ([double]$rpm)
  $newValue=Get-Eval $intRows ([double]$rpm)
  $diff=$newValue-$oldValue
  $step=if ($null -eq $previousDiff) {0.0} else {$diff-$previousDiff}
  if ($step -lt -0.000001 -or $step -gt 0.500001) { $gateFailures++ }
  if ([Math]::Abs($step) -gt $maxAbsStep) { $maxAbsStep=[Math]::Abs($step) }
  $intGate+=,[pscustomobject]@{
    rpm=$rpm;v6_6_db=[Math]::Round($oldValue,6);v7_3_db=[Math]::Round($newValue,6)
    diff_v7_3_minus_v6_6_db=[Math]::Round($diff,6)
    diff_step_since_previous_100rpm_db=[Math]::Round($step,6)
    monotonic_non_decreasing=($step -ge -0.000001);step_lte_0_5_db=($step -le 0.500001)
  }
  $previousDiff=$diff
}
if ($gateFailures -ne 0) { throw "INT differential gate failed: failures=$gateFailures max_step=$maxAbsStep" }
$intGate | Export-Csv -LiteralPath (Join-Path $target 'INT_diff_vs_V6.6_every100RPM.csv') -NoTypeInformation -Encoding UTF8

# B) Transmission MixerInput becomes 0 dB; every other object remains the same.
$txPath=Join-Path (Join-Path $target 'metadata\Event') $txName
$txBefore=Load-Doc (Join-Path (Join-Path $base 'metadata\Event') $txName)
$txDoc=Load-Doc $txPath
$txMap=Get-Map $txDoc
$txMixer=$txMap[$txMixerId]
if ($null -eq $txMixer -or $txMixer.GetAttribute('class') -ne 'MixerInput') { throw 'Transmission target MixerInput missing.' }
if ([Math]::Abs([double](Get-Val $txMixer 'volume')+0.5) -gt 0.000001) { throw 'V7.2 MixerInput is not -0.5 dB.' }
Set-Val $txMixer 'volume' '0'
Save-Doc $txDoc $txPath
$txAllowed=@{};$txAllowed[$txMixerId]=@('volume')
Assert-OnlyObjectPropertyChange 'Transmission' $txBefore $txDoc $txAllowed
if ((Get-Val (Get-Map $txDoc)[$txMixerId] 'volume') -ne '0') { throw 'Transmission MixerInput did not become 0 dB.' }

# C) Gearbox parent MultiSound gains become +3 dB; other properties stay unchanged.
$gearPath=Join-Path (Join-Path $target 'metadata\Event') $gearName
$gearBefore=Load-Doc (Join-Path (Join-Path $base 'metadata\Event') $gearName)
$gearDoc=Load-Doc $gearPath
$gearMap=Get-Map $gearDoc
$gearAllowed=@{}
foreach ($id in $gearIds) {
  $node=$gearMap[$id]
  if ($null -eq $node -or $node.GetAttribute('class') -ne 'MultiSound') { throw "Gearbox MultiSound missing: $id" }
  if ([Math]::Abs([double](Get-Val $node 'volume')+3.0) -gt 0.000001) { throw "Unexpected V7.2 gearbox gain: $id" }
  if (@($node.SelectNodes("relationship[@name='sounds']/destination")).Count -ne 4) { throw "Gearbox sample count changed: $id" }
  if (@($node.SelectNodes("relationship[@name='triggerConditions']/destination")).Count -ne 1) { throw "Gearbox trigger condition count changed: $id" }
  Set-Val $node 'volume' '3'
  $gearAllowed[$id]=@('volume')
}
Save-Doc $gearDoc $gearPath
Assert-OnlyObjectPropertyChange 'Gearbox' $gearBefore $gearDoc $gearAllowed
foreach ($id in $gearIds) {
  if ([Math]::Abs([double](Get-Val $gearMap[$id] 'volume')-3.0) -gt 0.000001) { throw "Gearbox parent is not +3 dB: $id" }
}

# INT object scope: one curve relationship, two existing tail points, and 51 new point nodes.
$intBaseDoc=Load-Doc (Join-Path (Join-Path $base 'metadata\Event') $intName)
$intBaseMap=Get-Map $intBaseDoc
$intAfterMap=Get-Map $intDoc
if ($intAfterMap.Count -ne ($intBaseMap.Count+51)) { throw "INT object count unexpected: base=$($intBaseMap.Count) now=$($intAfterMap.Count)" }
foreach ($id in $intBaseMap.Keys) {
  if (-not $intAfterMap.ContainsKey($id)) { throw "INT existing object disappeared: $id" }
  $ignoreProps=@();$ignoreRels=@()
  if ($id -eq $intCurveId) { $ignoreRels=@('automationPoints') }
  if ($id -eq $oldIdByPosition['4200'] -or $id -eq $oldIdByPosition['4700']) { $ignoreProps=@('value') }
  if ((Get-ObjectSignature $intBaseMap[$id] $ignoreProps $ignoreRels) -cne (Get-ObjectSignature $intAfterMap[$id] $ignoreProps $ignoreRels)) { throw "INT mutation outside target curve/points: $id" }
}
$newPointCount=0
foreach ($id in $intAfterMap.Keys) {
  if (-not $intBaseMap.ContainsKey($id)) {
    if ($intAfterMap[$id].GetAttribute('class') -ne 'AutomationPoint') { throw "Unexpected new INT object class: $id" }
    $newPointCount++
  }
}
if ($newPointCount -ne 51) { throw "Unexpected new INT point count: $newPointCount" }


# Only the requested three Event XML files may differ from V7.2.
$baseEventDir=Join-Path $base 'metadata\Event'
$targetEventDir=Join-Path $target 'metadata\Event'
$allowedEventFiles=@($intName,$txName,$gearName)
$eventScope=@()
foreach ($f in Get-ChildItem -LiteralPath $baseEventDir -File) {
  $srcHash=Get-Sha $f.FullName
  $dst=Join-Path $targetEventDir $f.Name
  $dstHash=Get-Sha $dst
  $changed=($srcHash -ne $dstHash)
  if ($changed -and $allowedEventFiles -notcontains $f.Name) { throw "Untouched Event XML changed: $($f.Name)" }
  if (-not $changed -and $allowedEventFiles -contains $f.Name) { throw "Expected Event XML did not change: $($f.Name)" }
  $eventScope+=,[pscustomobject]@{file=$f.Name;v7_2_sha256=$srcHash;v7_3_sha256=$dstHash;changed=$changed}
}
$eventScope | Export-Csv -LiteralPath (Join-Path $target 'event_scope_hashes.csv') -NoTypeInformation -Encoding UTF8

# EXT, Turbo and Backfire Event XML and source assets must be byte-identical to V7.2.
$immutableEvents=[ordered]@{
  engine_ext='{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml'
  turbo='{bb5ce742-b4ee-41bf-b46e-32ec99f74d92}.xml'
  backfire='{6b65983c-fc2f-4bfa-ad3f-cec8e7125c0c}.xml'
}
$immutableRows=@()
foreach ($label in $immutableEvents.Keys) {
  $name=$immutableEvents[$label]
  $hBase=Get-Sha (Join-Path $baseEventDir $name)
  $hTarget=Get-Sha (Join-Path $targetEventDir $name)
  if ($hBase -ne $hTarget) { throw "$label Event XML changed." }
  $immutableRows+=,[pscustomobject]@{component=$label;kind='Event XML';file=$name;sha256=$hTarget;matches_v7_2=$true}
}
$assetRootBase=Join-Path $base 'assets\master_bank'
$assetRootTarget=Join-Path $target 'assets\master_bank'
foreach ($bucket in @('evo_cars_us_ferrari_sf_25_engine_ext','evo_cars_us_ferrari_sf_25_turbo','evo_cars_us_ferrari_sf_25_backfire')) {
  $mapBase=Get-FileMap (Join-Path $assetRootBase $bucket)
  $mapTarget=Get-FileMap (Join-Path $assetRootTarget $bucket)
  if ($mapBase.Count -ne $mapTarget.Count) { throw "$bucket asset count changed." }
  foreach ($rel in $mapBase.Keys) {
    if ($mapBase[$rel] -ne $mapTarget[$rel]) { throw "$bucket asset changed: $rel" }
    $immutableRows+=,[pscustomobject]@{component=$bucket;kind='Asset';file=$rel;sha256=$mapTarget[$rel];matches_v7_2=$true}
  }
}
$immutableRows | Export-Csv -LiteralPath (Join-Path $target 'EXT_Turbo_Backfire_untouched_hashes.csv') -NoTypeInformation -Encoding UTF8
Write-Output "STATIC_GATES=PASS INT_POINTS=$($intRows.Count) NEW_POINTS=$newPointCount MAX_100RPM_DIFF_STEP=$([Math]::Round($maxAbsStep,6))"
Write-Output 'TRANSMISSION_MIXER_INPUT=0dB'
Write-Output 'GEARBOX_PARENT=+3dB x2'
Write-Output 'EXT_TURBO_BACKFIRE=BYTE_IDENTICAL'

# Rebuild the FMOD bank with ACEconv Vorbis quality 0.8.
$fmodLog=Join-Path $target 'fmodbank_build.log'
New-Item -ItemType Directory -Path $fmodOut | Out-Null
$hadVorbis=Test-Path Env:ACECONV_BANK_VORBIS
$oldVorbis=$env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS='0.8'
try {
  & $ace fmodbank $target $fmodOut *> $fmodLog
  $fmodCode=$LASTEXITCODE
} finally {
  if ($hadVorbis) { $env:ACECONV_BANK_VORBIS=$oldVorbis } else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
if ($fmodCode -ne 0) { if (Test-Path $fmodLog) { Get-Content $fmodLog -Tail 80 }; throw "aceconv fmodbank failed: exit $fmodCode" }
$builtBank=Get-ChildItem -LiteralPath $fmodOut -File -Recurse | Where-Object Name -eq 'master_bank_template.bank' | Select-Object -First 1
$builtStrings=Get-ChildItem -LiteralPath $fmodOut -File -Recurse | Where-Object Name -eq 'master_bank_template.strings.bank' | Select-Object -First 1
if ($null -eq $builtBank -or $builtBank.Length -le 0 -or $null -eq $builtStrings -or $builtStrings.Length -le 0) { throw 'FMOD bank or strings bank missing/empty.' }

$payload=Join-Path $target '_package_payload'
$payloadFilesBefore=@(Get-ChildItem -LiteralPath $payload -File -Recurse)
$payloadBank=@($payloadFilesBefore | Where-Object Name -eq 'master_bank.bank')
$payloadStrings=@($payloadFilesBefore | Where-Object Name -eq 'master_bank.strings.bank')
if ($payloadFilesBefore.Count -ne 516 -or $payloadBank.Count -ne 1 -or $payloadStrings.Count -ne 1) { throw "V7.3 payload shape invalid: files=$($payloadFilesBefore.Count)" }
$sourceStringsHash=Get-Sha $payloadStrings[0].FullName
$baseStrings=@(Get-ChildItem -LiteralPath (Join-Path $base '_package_payload') -File -Recurse | Where-Object Name -eq 'master_bank.strings.bank')
$baseStringsHash=$null
if ($baseStrings.Count -eq 1) { $baseStringsHash=Get-Sha $baseStrings[0].FullName }
if ($baseStrings.Count -ne 1 -or $baseStringsHash -ne $sourceStringsHash) { throw 'V7.2 packaged strings.bank baseline mismatch.' }
# Preserve the original V7.2 packaged strings.bank; use the newly compiled master_bank.bank only.
$stringsPreserved=$true
Copy-Item -LiteralPath $builtBank.FullName -Destination $payloadBank[0].FullName -Force
$projectBank=Join-Path $target '_bank\master_bank_template.bank'
if (Test-Path -LiteralPath $projectBank) { Copy-Item -LiteralPath $builtBank.FullName -Destination $projectBank -Force }
$bankHash=Get-Sha $payloadBank[0].FullName

# All non-bank package files must remain identical to V7.2.
$basePayload=Join-Path $base '_package_payload'
$basePayloadMap=Get-FileMap $basePayload
$payloadMap=Get-FileMap $payload
if ($basePayloadMap.Count -ne 516 -or $payloadMap.Count -ne 516) { throw "Payload file count mismatch: base=$($basePayloadMap.Count), current=$($payloadMap.Count)" }
$payloadDiffs=@()
foreach ($rel in $basePayloadMap.Keys) {
  if (-not $payloadMap.ContainsKey($rel)) { throw "Payload file missing: $rel" }
  if ($basePayloadMap[$rel] -ne $payloadMap[$rel]) {
    if ($rel -notmatch '(^|\\)master_bank\.bank$') { throw "Unexpected payload change from V7.2: $rel" }
    $payloadDiffs+=$rel
  }
}
if ($payloadDiffs.Count -ne 1) { throw "Expected only master_bank.bank to change; diffs=$($payloadDiffs.Count)" }
$payloadHashRows=@()
foreach ($f in Get-ChildItem -LiteralPath $payload -File -Recurse | Sort-Object FullName) {
  $rel=$f.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\')
  $payloadHashRows+=,[pscustomobject]@{file=$rel;bytes=$f.Length;sha256=(Get-Sha $f.FullName)}
}
$payloadHashRows | Export-Csv -LiteralPath (Join-Path $target 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8

# Pack preview and require 32 errors / 5 warnings with no diagnostic drift from V7.2.
$packLog=Join-Path $target 'pack.log'
$hadVorbis=Test-Path Env:ACECONV_BANK_VORBIS
$oldVorbis=$env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS='0.8'
try { & $ace pack $payload $preview *> $packLog; $packCode=$LASTEXITCODE }
finally {
  if ($hadVorbis) { $env:ACECONV_BANK_VORBIS=$oldVorbis } else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
if ($packCode -ne 0) { if (Test-Path $packLog) { Get-Content $packLog -Tail 80 }; throw "aceconv pack failed: exit $packCode" }
if (-not (Test-Path -LiteralPath $preview) -or (Get-Item -LiteralPath $preview).Length -le 0) { throw 'V7.3 preview missing or empty.' }

$baseCheck=Join-Path $target 'check-car_baseline_v7_2.txt'
$newCheck=Join-Path $target 'check-car_v7_3.txt'
& $ace check-car $basePreview *> $baseCheck
$baseCheckCode=$LASTEXITCODE
& $ace check-car $preview *> $newCheck
$newCheckCode=$LASTEXITCODE
$baseDiag=@(Get-Content $baseCheck | Where-Object { $_ -match '^\s*(ERROR|warn)\b' } | ForEach-Object { $_.Trim() } | Sort-Object)
$newDiag=@(Get-Content $newCheck | Where-Object { $_ -match '^\s*(ERROR|warn)\b' } | ForEach-Object { $_.Trim() } | Sort-Object)
$baseErrors=@($baseDiag | Where-Object { $_ -match '^ERROR\b' }).Count
$baseWarnings=@($baseDiag | Where-Object { $_ -match '^warn\b' }).Count
$newErrors=@($newDiag | Where-Object { $_ -match '^ERROR\b' }).Count
$newWarnings=@($newDiag | Where-Object { $_ -match '^warn\b' }).Count
$diagnosticDiff=@(Compare-Object -ReferenceObject $baseDiag -DifferenceObject $newDiag -CaseSensitive)
if ($diagnosticDiff.Count -eq 0) {
  'No diagnostic differences from V7.2.' | Set-Content -LiteralPath (Join-Path $target 'check-car_diff.txt') -Encoding UTF8
} else {
  $diagnosticDiff | Format-Table -AutoSize | Out-String | Set-Content -LiteralPath (Join-Path $target 'check-car_diff.txt') -Encoding UTF8
}
if ($baseErrors -ne 32 -or $baseWarnings -ne 5) { throw "V7.2 baseline check-car unexpected: $baseErrors errors / $baseWarnings warnings." }
if ($newErrors -ne 32 -or $newWarnings -ne 5 -or $diagnosticDiff.Count -ne 0) { throw "V7.3 check-car regression: $newErrors/$newWarnings; diffs=$($diagnosticDiff.Count)" }


# Unpack preview and compare all 516 payload files by SHA-256.
$unpackLog=Join-Path $target 'unpack.log'
& $ace unpack $preview $roundtrip *> $unpackLog
$unpackCode=$LASTEXITCODE
if ($unpackCode -ne 0) { if (Test-Path $unpackLog) { Get-Content $unpackLog -Tail 80 }; throw "aceconv unpack failed: exit $unpackCode" }
$roundMap=Get-FileMap $roundtrip
$missing=@($payloadMap.Keys | Where-Object { -not $roundMap.ContainsKey($_) })
$extra=@($roundMap.Keys | Where-Object { -not $payloadMap.ContainsKey($_) })
$mismatches=@()
foreach ($rel in $payloadMap.Keys) {
  if ($roundMap.ContainsKey($rel) -and $roundMap[$rel] -ne $payloadMap[$rel]) { $mismatches+=$rel }
}
if ($roundMap.Count -ne 516 -or $missing.Count -ne 0 -or $extra.Count -ne 0 -or $mismatches.Count -ne 0) {
  throw "V7.3 roundtrip failed: files=$($roundMap.Count), missing=$($missing.Count), extra=$($extra.Count), mismatches=$($mismatches.Count)"
}
$packageHash=Get-Sha $preview
[ordered]@{
  result='PASS';package=$preview;package_sha256=$packageHash
  payload_files=$payloadMap.Count;roundtrip_files=$roundMap.Count
  missing=$missing;extra=$extra;sha256_mismatches=$mismatches;aceconv_vorbis='0.8'
} | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $target 'roundtrip_report.json') -Encoding UTF8

# Ensure V7.2 project and preview remain unchanged, including original timestamps.
$sourceUnchanged=Assert-SourceUnchanged $base $sourceSnapshot
if ((Get-Sha $basePreview) -ne $basePackageHash) { throw 'V7.2 preview package hash changed during V7.3 build.' }

# Write reproducible gate metadata.
$intSummary=[ordered]@{
  range_rpm='4200..5500';lower_flat_db=-5;upper_flat_db=0
  shape='bounded-slope smoothstep: sin-squared derivative ramps over 20% at both ends, constant-slope center'
  control_point_spacing_rpm=25
  comparison='V7.3 minus V6.6 at every 100 RPM from 0 to 15000'
  monotonic_non_decreasing=$true
  max_100rpm_difference_step_db=[Math]::Round($maxAbsStep,9)
  step_limit_db=0.5;failures=$gateFailures;result='PASS'
}
$manifest=[ordered]@{
  version='V7.3';base_project='V7.2 only';base_project_path=$base;base_preview_sha256=$basePackageHash
  built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
  build_tool=$ace;aceconv_bank_vorbis='0.8'
  INT=$intSummary
  Transmission=[ordered]@{MixerInput_volume_db=0;only_requested_property_changed=$true}
  Gearbox=[ordered]@{parent_MultiSound_volume_db=3;parent_count=2;other_properties_unchanged=$true}
  untouched=[ordered]@{engine_ext=$true;turbo=$true;backfire=$true;event_xml_and_source_assets_byte_identical_to_v7_2=$true}
  payload=[ordered]@{files=$payloadMap.Count;only_changed_file_vs_v7_2='master_bank.bank';strings_bank_identical_to_v7_2=$stringsPreserved}
  check_car=[ordered]@{baseline_errors=$baseErrors;baseline_warnings=$baseWarnings;v7_3_errors=$newErrors;v7_3_warnings=$newWarnings;diagnostic_differences=$diagnosticDiff.Count;baseline_exit_code=$baseCheckCode;preview_exit_code=$newCheckCode;result='PASS'}
  roundtrip=[ordered]@{files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;result='PASS'}
  package=[ordered]@{path=$preview;bytes=(Get-Item -LiteralPath $preview).Length;sha256=$packageHash;master_bank_sha256=$bankHash}
  source_v7_2=[ordered]@{files=$sourceSnapshot.Count;unchanged_failures=$sourceUnchanged;timestamps_manually_modified=$false}
  installed=$false
}
$manifest | ConvertTo-Json -Depth 16 | Set-Content -LiteralPath (Join-Path $target 'V7.3_manifest.json') -Encoding UTF8
@(
  'Ferrari SF-25 Sound Edition V7.3 preview'
  ('Base project: '+$base)
  ('Preview: '+$preview)
  ('Preview SHA-256: '+$packageHash)
  'INT: -5 dB flat through 4200 RPM; bounded-slope smoothstep to 0 dB at 5500 RPM.'
  ('INT differential gate: V7.3 minus V6.6, every 100 RPM; maximum step '+$maxAbsStep+' dB; limit 0.5 dB.')
  'Transmission MixerInput: 0 dB.'
  'Gearbox parent MultiSound gains: +3 dB x2.'
  'EXT/Turbo/Backfire: Event XML and source assets byte-identical to V7.2.'
  ('aceconv: '+$ace+'; ACECONV_BANK_VORBIS=0.8')
  ('check-car: '+$newErrors+' errors / '+$newWarnings+' warnings; diagnostic differences '+$diagnosticDiff.Count)
  ('roundtrip: '+$roundMap.Count+' files; missing 0; extra 0; hash mismatches 0')
  'Installed: false'
  'Filesystem timestamps were not manually modified.'
) | Set-Content -LiteralPath (Join-Path $target 'build_log.txt') -Encoding UTF8

# Archive preview and evidence; no manual timestamp edits.
New-Item -ItemType Directory -Path $archive | Out-Null
$archiveNames=@(
  (Split-Path -Leaf $preview),'master_bank.bank','INT_diff_vs_V6.6_every100RPM.csv',
  'event_scope_hashes.csv','EXT_Turbo_Backfire_untouched_hashes.csv','payload_file_hashes.csv',
  'check-car_baseline_v7_2.txt','check-car_v7_3.txt','check-car_diff.txt',
  'roundtrip_report.json','V7.3_manifest.json','build_log.txt',
  'fmodbank_build.log','pack.log','unpack.log','build_sf25_audiofix_v7_3.ps1'
)
foreach ($name in $archiveNames) {
  $srcPath=if ($name -eq (Split-Path -Leaf $preview)) { $preview }
    elseif ($name -eq 'master_bank.bank') { $payloadBank[0].FullName }
    elseif ($name -eq 'build_sf25_audiofix_v7_3.ps1') { Join-Path $work $name }
    else { Join-Path $target $name }
  if (-not (Test-Path -LiteralPath $srcPath)) { throw "Archive source missing: $srcPath" }
  Copy-Item -LiteralPath $srcPath -Destination $archive
}
$archiveEntries=@()
foreach ($f in Get-ChildItem -LiteralPath $archive -File | Sort-Object Name) {
  $archiveEntries+=,[pscustomobject]@{file=$f.Name;bytes=$f.Length;sha256=(Get-Sha $f.FullName);last_write_time_utc=$f.LastWriteTimeUtc.ToString('o')}
}
[ordered]@{
  version='V7.3';archive_path=$archive
  created_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
  package_sha256=$packageHash;files=$archiveEntries
  timestamps_manually_modified=$false;installed=$false
} | ConvertTo-Json -Depth 12 | Set-Content -LiteralPath (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$sumLines=@()
foreach ($f in Get-ChildItem -LiteralPath $archive -File | Where-Object Name -ne 'SHA256SUMS.txt' | Sort-Object Name) {
  $sumLines+=((Get-Sha $f.FullName)+'  '+$f.Name)
}
$sumLines | Set-Content -LiteralPath (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII
$sumFailures=@()
foreach ($line in Get-Content -LiteralPath (Join-Path $archive 'SHA256SUMS.txt')) {
  if ($line -match '^([A-Fa-f0-9]{64})  (.+)$') {
    $expected=$Matches[1].ToUpperInvariant();$path=Join-Path $archive $Matches[2]
    if (-not (Test-Path -LiteralPath $path) -or (Get-Sha $path) -ne $expected) { $sumFailures+=$Matches[2] }
  } else { $sumFailures+=('invalid_line:'+ $line) }
}
if ($sumFailures.Count -ne 0) { throw "Archive SHA256 verification failed: $($sumFailures -join ', ')" }
if ((Get-ChildItem -LiteralPath $archive -File).Count -ne ($archiveEntries.Count+2)) { throw 'Archive file count mismatch.' }

Write-Output '--- V7.3 BUILD VERIFIED ---'
Write-Output "PROJECT=$target"
Write-Output "PREVIEW=$preview"
Write-Output "PACKAGE_BYTES=$((Get-Item -LiteralPath $preview).Length)"
Write-Output "PACKAGE_SHA256=$packageHash"
Write-Output "INT_GATE=PASS POINTS=$($intRows.Count) NEW_POINTS=$newPointCount MAX_DIFF_STEP_100RPM=$([Math]::Round($maxAbsStep,6))"
Write-Output 'TRANSMISSION_MIXER_INPUT=0dB'
Write-Output 'GEARBOX_PARENT=+3dB x2'
Write-Output 'EXT_TURBO_BACKFIRE=BYTE_IDENTICAL'
Write-Output "CHECK_CAR_BASELINE=$baseErrors/$baseWarnings V7_3=$newErrors/$newWarnings DIFF=$($diagnosticDiff.Count)"
Write-Output "ROUNDTRIP=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"
Write-Output "V7_2_SOURCE_FILES=$($sourceSnapshot.Count) UNCHANGED=$sourceUnchanged"
Write-Output "ARCHIVE=$archive FILES=$((Get-ChildItem -LiteralPath $archive -File).Count) SHA256SUMS=$($sumLines.Count) VERIFIED=PASS"
Write-Output 'INSTALLED=FALSE TIMESTAMPS_MANUALLY_MODIFIED=FALSE'
