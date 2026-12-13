$ErrorActionPreference = 'Stop'
$culture = [Globalization.CultureInfo]::InvariantCulture
$work = Join-Path (Get-Location) 'work'
$base = Join-Path $work 'sf25_audiofix_v7_3_project'
$basePreview = Join-Path $work 'SF25_Experience_audiofix_v7_3_preview.kspkg'
$target = Join-Path $work 'sf25_audiofix_v7_4_project'
$preview = Join-Path $work 'SF25_Experience_audiofix_v7_4_preview.kspkg'
$fmodOut = Join-Path $work 'sf25_audiofix_v7_4_fmodbank'
$roundtrip = Join-Path $work 'sf25_audiofix_v7_4_roundtrip'
$bankStage = Join-Path $work 'v7_4_bank_stage'
$bankOnly = Join-Path $work 'v7_4_bank_only.kspkg'
$decompile = Join-Path $work 'v7_4_bank_decompiled_project'
$v73Decompile = Join-Path $work 'v7_3_bank_decompile_probe'
$v66Decompile = Join-Path $work 'v6_6_bank_decompiled_project'
$archive = 'D:\SF-25 Experience\versions\V7.4'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$intName = '{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
$extName = '{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml'
$intCurveId = '{d5c4630c-c4ce-46df-b0cc-8da8604d1dee}'
$intAutomatorId = '{89aae015-5e6d-4439-bbbe-4a1cb47e74a7}'
$extMasterId = '{8e79c161-979d-4f61-8292-e77c54f33a34}'
$extEventFile = $extName
$intEventFile = $intName
foreach ($p in @($base,$basePreview,$ace,$v73Decompile,$v66Decompile)) {
  if (-not (Test-Path -LiteralPath $p)) { throw "Required input missing: $p" }
}
foreach ($p in @($target,$preview,$fmodOut,$roundtrip,$bankStage,$bankOnly,$decompile,$archive)) {
  if (Test-Path -LiteralPath $p) { throw "Refusing to overwrite existing V7.4 output: $p" }
}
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
    if ($a.X -lt $X -and $b.X -gt $X) {
      $t=($X-$a.X)/($b.X-$a.X)
      return ([double]$a.Y+(([double]$b.Y-[double]$a.Y)*$t))
    }
  }
  throw "Interpolation failed at $X"
}
function New-AutomationPoint([System.Xml.XmlDocument]$Doc,[hashtable]$Map,[double]$X,[double]$Y) {
  $id='{'+[guid]::NewGuid().ToString()+'}'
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
    $parts+=('P:'+$name+'='+$p.InnerText)
  }
  foreach ($r in $Obj.SelectNodes('relationship')) {
    $name=[string]$r.GetAttribute('name')
    if ($IgnoreRelationships -contains $name) { continue }
    $dest=@($r.SelectNodes('destination') | ForEach-Object { [string]$_.InnerText })
    $parts+=('R:'+$name+'='+[string]::Join(',',$dest))
  }
  return [string]::Join('|',$parts)
}
function Assert-SourceUnchanged([string]$Root,[hashtable]$Snapshot) {
  $errors=@()
  foreach ($rel in $Snapshot.Keys) {
    $path=Join-Path $Root $rel
    if (-not (Test-Path -LiteralPath $path)) { $errors+="missing:$rel";continue }
    $f=Get-Item -LiteralPath $path;$old=$Snapshot[$rel]
    if ($f.Length -ne $old.bytes -or $f.LastWriteTimeUtc.Ticks -ne $old.ticks -or (Get-Sha $path) -ne $old.sha256) { $errors+="changed:$rel" }
  }
  if ($errors.Count) { throw "V7.3 source mutated: $($errors -join '; ')" }
  return 0
}
function Assert-OnlyEventObjectsChanged([System.Xml.XmlDocument]$Before,[System.Xml.XmlDocument]$After,[hashtable]$AllowedObjectChanges,[string]$Label) {
  $a=Get-Map $Before;$b=Get-Map $After
  if ($b.Count -lt $a.Count) { throw "$Label object count decreased: $($a.Count) -> $($b.Count)" }
  foreach ($id in $a.Keys) {
    if (-not $b.ContainsKey($id)) { throw "$Label object disappeared: $id" }
    $ignoreProps=@();$ignoreRels=@()
    if ($AllowedObjectChanges.ContainsKey($id)) {
      $rule=$AllowedObjectChanges[$id]
      $ignoreProps=@($rule.properties);$ignoreRels=@($rule.relationships)
    }
    if ((Get-ObjectSignature $a[$id] $ignoreProps $ignoreRels) -cne (Get-ObjectSignature $b[$id] $ignoreProps $ignoreRels)) {
      throw "$Label unexpected object mutation: $id"
    }
  }
  foreach ($id in $b.Keys) {
    if (-not $a.ContainsKey($id) -and $b[$id].GetAttribute('class') -ne 'AutomationPoint') { throw "$Label unexpected new object class: $id" }
  }
}

Write-Output 'SNAPSHOT: V7.3 source files, timestamps and preview hash.'
$sourceSnapshot=@{}
foreach ($f in Get-ChildItem -LiteralPath $base -File -Recurse) {
  $rel=$f.FullName.Substring($base.TrimEnd('\').Length).TrimStart('\')
  $sourceSnapshot[$rel]=[pscustomobject]@{bytes=$f.Length;sha256=(Get-Sha $f.FullName);ticks=$f.LastWriteTimeUtc.Ticks}
}
$basePreviewHash=Get-Sha $basePreview
$basePayload=Join-Path $base '_package_payload'
$basePayloadMap=Get-FileMap $basePayload
if ($basePayloadMap.Count -ne 516) { throw "Unexpected V7.3 payload count: $($basePayloadMap.Count)" }
$baseStringsPath=Join-Path $basePayload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
$baseStringsHash=Get-Sha $baseStringsPath
New-Item -ItemType Directory -Path $target | Out-Null
Get-ChildItem -LiteralPath $base -Force | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force }
$copiedMap=Get-FileMap $target
if ($copiedMap.Count -ne $sourceSnapshot.Count) { throw "V7.3 project copy count mismatch: $($copiedMap.Count) vs $($sourceSnapshot.Count)" }
foreach ($rel in $sourceSnapshot.Keys) {
  if ($copiedMap[$rel] -ne $sourceSnapshot[$rel].sha256) { throw "V7.3 project copy hash mismatch: $rel" }
}

# INT compiled-floor compensation: source -85 dB nodes compile to -80 dB.
$intPath=Join-Path (Join-Path $target 'metadata\Event') $intName
$intBefore=Load-Doc (Join-Path (Join-Path $base 'metadata\Event') $intName)
$intDoc=Load-Doc $intPath
$intMap=Get-Map $intDoc
$curve=$intMap[$intCurveId]
$automator=$intMap[$intAutomatorId]
if ($null -eq $curve -or $curve.GetAttribute('class') -ne 'AutomationCurve') { throw 'INT RPM AutomationCurve missing.' }
if ($null -eq $automator -or (Get-Val $automator 'nameOfPropertyBeingAutomated').Trim() -ne 'volume') { throw 'INT master volume Automator missing.' }
$oldRows=Get-Rows $curve $intMap
if ($oldRows.Count -ne 56) { throw "Unexpected V7.3 INT point count: $($oldRows.Count)" }
$oldByPosition=@{}
foreach ($row in $oldRows) { $oldByPosition[[string]([int]$row.X)]=$row.Id }
foreach ($rpm in @(0,100,300,4200,5500)) { if (-not $oldByPosition.ContainsKey([string]$rpm)) { throw "Missing V7.3 INT anchor: $rpm" } }
if ([Math]::Abs([double](Get-Val $intMap[$oldByPosition['0']] 'value')+85.0) -gt 0.000001) { throw 'Unexpected V7.3 INT 0 RPM value.' }
if ([Math]::Abs([double](Get-Val $intMap[$oldByPosition['100']] 'value')+85.0) -gt 0.000001) { throw 'Unexpected V7.3 INT 100 RPM value.' }
if ([Math]::Abs([double](Get-Val $intMap[$oldByPosition['300']] 'value')+5.0) -gt 0.000001) { throw 'Unexpected V7.3 INT 300 RPM value.' }
$lowPoints=@(
  @(200,-40.5),@(300,-1.0),@(400,-1.5),@(500,-2.0),@(600,-2.5),
  @(700,-3.0),@(800,-3.5),@(900,-4.0),@(1000,-4.5),@(1100,-5.0)
)
$curveRel=$curve.SelectSingleNode("relationship[@name='automationPoints']")
if ($null -eq $curveRel) { throw 'INT curve automationPoints relationship missing.' }
$newIds=@($oldByPosition['0'],$oldByPosition['100'])
$newPointCount=0
foreach ($item in $lowPoints) {
  $rpm=[double]$item[0];$value=[double]$item[1]
  if ($rpm -eq 300) {
    $id=$oldByPosition['300']
    Set-Val $intMap[$id] 'value' $value.ToString('G9',$culture)
  } else {
    $id=New-AutomationPoint $intDoc $intMap $rpm $value
    $newPointCount++
  }
  $newIds+=,$id
}
foreach ($row in $oldRows) { if ($row.X -ge 4200) { $newIds+=,$row.Id } }
while ($curveRel.HasChildNodes) { [void]$curveRel.RemoveChild($curveRel.FirstChild) }
foreach ($id in $newIds) { $d=$intDoc.CreateElement('destination');$d.InnerText=$id;[void]$curveRel.AppendChild($d) }
$intRows=Get-Rows $curve $intMap
if ($intRows.Count -ne 65 -or $newPointCount -ne 9) { throw "INT curve point count mismatch: $($intRows.Count), new=$newPointCount" }
$expectedLow=@(@(0,-85),@(100,-85),@(200,-40.5),@(300,-1),@(400,-1.5),@(500,-2),@(600,-2.5),@(700,-3),@(800,-3.5),@(900,-4),@(1000,-4.5),@(1100,-5),@(4200,-5))
foreach ($expected in $expectedLow) {
  $hit=@($intRows | Where-Object { [Math]::Abs($_.X-[double]$expected[0]) -lt 0.000001 })
  if ($hit.Count -ne 1 -or [Math]::Abs($hit[0].Y-[double]$expected[1]) -gt 0.00001) { throw "INT source curve mismatch at $($expected[0]) RPM." }
}
Save-Doc $intDoc $intPath
$intAllowed=@{}
$intAllowed[$intCurveId]=@{properties=@();relationships=@('automationPoints')}
$intAllowed[$oldByPosition['300']]=@{properties=@('value');relationships=@()}
Assert-OnlyEventObjectsChanged $intBefore $intDoc $intAllowed 'INT'
$intBaseMap=Get-Map $intBefore;$intAfterMap=Get-Map $intDoc
if ($intAfterMap.Count -ne ($intBaseMap.Count+9)) { throw 'INT object count delta is not exactly +9.' }
foreach ($id in $intAfterMap.Keys) {
  if (-not $intBaseMap.ContainsKey($id) -and $intAfterMap[$id].GetAttribute('class') -ne 'AutomationPoint') { throw "Unexpected added INT object: $id" }
}


# EXT: exactly +5 dB at the EventMixerMaster base volume.
$extPath=Join-Path (Join-Path $target 'metadata\Event') $extName
$extBefore=Load-Doc (Join-Path (Join-Path $base 'metadata\Event') $extName)
$extDoc=Load-Doc $extPath
$extMap=Get-Map $extDoc
$extMaster=$extMap[$extMasterId]
if ($null -eq $extMaster -or $extMaster.GetAttribute('class') -ne 'EventMixerMaster') { throw 'EXT EventMixerMaster missing.' }
$extOld=[double](Get-Val $extMaster 'volume')
if ([Math]::Abs($extOld-(-2.0)) -gt 0.000001) { throw "Unexpected V7.3 EXT master volume: $extOld" }
Set-Val $extMaster 'volume' '3'
Save-Doc $extDoc $extPath
$extAllowed=@{}
$extAllowed[$extMasterId]=@{properties=@('volume');relationships=@()}
Assert-OnlyEventObjectsChanged $extBefore $extDoc $extAllowed 'EXT'
if ([Math]::Abs([double](Get-Val $extMaster 'volume')-3.0) -gt 0.000001) { throw 'EXT master volume is not +3 dB.' }

# Only INT and EXT Event XML may change vs V7.3.
$eventBase=Join-Path $base 'metadata\Event'
$eventTarget=Join-Path $target 'metadata\Event'
$allowedEventFiles=@($intName,$extName)
$eventScope=@()
foreach ($f in Get-ChildItem -LiteralPath $eventBase -File) {
  $srcHash=Get-Sha $f.FullName
  $dst=Join-Path $eventTarget $f.Name
  $dstHash=Get-Sha $dst
  $changed=($srcHash -ne $dstHash)
  if ($changed -and $allowedEventFiles -notcontains $f.Name) { throw "Untouched Event XML changed: $($f.Name)" }
  if (-not $changed -and $allowedEventFiles -contains $f.Name) { throw "Expected Event XML did not change: $($f.Name)" }
  $eventScope+=,[pscustomobject]@{file=$f.Name;v7_3_sha256=$srcHash;v7_4_sha256=$dstHash;changed=$changed}
}
$eventScope | Export-Csv -LiteralPath (Join-Path $target 'event_scope_hashes.csv') -NoTypeInformation -Encoding UTF8
Write-Output "STATIC_GATES=PASS INT_POINTS=$($intRows.Count) NEW_POINTS=$newPointCount EXT_MASTER=-2->+3dB"

# Compile bank at Vorbis quality 0.8.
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
if ($null -eq $builtBank) { throw 'Compiled master_bank_template.bank not found.' }
$payload=Join-Path $target '_package_payload'
$payloadBankPath=Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
$projectBankPath=Join-Path $target '_bank\master_bank_template.bank'
Copy-Item -LiteralPath $builtBank.FullName -Destination $projectBankPath -Force
Copy-Item -LiteralPath $builtBank.FullName -Destination $payloadBankPath -Force
if ((Get-Sha (Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank')) -ne $baseStringsHash) { throw 'V7.3 strings bank unexpectedly changed.' }
$payloadBaseMap=Get-FileMap $basePayload
$payloadMap=Get-FileMap $payload
if ($payloadBaseMap.Count -ne 516 -or $payloadMap.Count -ne 516) { throw "Payload count mismatch: base=$($payloadBaseMap.Count), current=$($payloadMap.Count)" }
$payloadDiffs=@()
foreach ($rel in $payloadBaseMap.Keys) {
  if (-not $payloadMap.ContainsKey($rel)) { throw "Payload file missing: $rel" }
  if ($payloadBaseMap[$rel] -ne $payloadMap[$rel]) {
    if ($rel -notmatch '(^|\\)master_bank\.bank$') { throw "Unexpected package payload change: $rel" }
    $payloadDiffs+=$rel
  }
}
if ($payloadDiffs.Count -ne 1) { throw "Expected only master_bank.bank payload difference; got $($payloadDiffs.Count)." }
$payloadHashRows=@()
foreach ($f in Get-ChildItem -LiteralPath $payload -File -Recurse | Sort-Object FullName) {
  $rel=$f.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\')
  $payloadHashRows+=,[pscustomobject]@{file=$rel;bytes=$f.Length;sha256=(Get-Sha $f.FullName)}
}
$payloadHashRows | Export-Csv -LiteralPath (Join-Path $target 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8

# Pack preview and compare check-car diagnostics to V7.3.
$packLog=Join-Path $target 'pack.log'
$hadVorbis=Test-Path Env:ACECONV_BANK_VORBIS
$oldVorbis=$env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS='0.8'
try { & $ace pack $payload $preview *> $packLog; $packCode=$LASTEXITCODE }
finally {
  if ($hadVorbis) { $env:ACECONV_BANK_VORBIS=$oldVorbis } else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
if ($packCode -ne 0) { if (Test-Path $packLog) { Get-Content $packLog -Tail 80 }; throw "aceconv pack failed: exit $packCode" }
if (-not (Test-Path -LiteralPath $preview) -or (Get-Item -LiteralPath $preview).Length -le 0) { throw 'V7.4 preview missing or empty.' }
$baseCheck=Join-Path $target 'check-car_baseline_v7_3.txt'
$newCheck=Join-Path $target 'check-car_v7_4.txt'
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
  'No diagnostic differences from V7.3.' | Set-Content -LiteralPath (Join-Path $target 'check-car_diff.txt') -Encoding UTF8
} else {
  $diagnosticDiff | Format-Table -AutoSize | Out-String | Set-Content -LiteralPath (Join-Path $target 'check-car_diff.txt') -Encoding UTF8
}
if ($baseErrors -ne 32 -or $baseWarnings -ne 5) { throw "V7.3 check-car baseline unexpected: $baseErrors errors / $baseWarnings warnings." }
if ($newErrors -ne 32 -or $newWarnings -ne 5 -or $diagnosticDiff.Count -ne 0) { throw "V7.4 check-car regression: $newErrors/$newWarnings; diffs=$($diagnosticDiff.Count)" }

# Unpack exact preview and compare all payload hashes.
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
  throw "V7.4 roundtrip failed: files=$($roundMap.Count), missing=$($missing.Count), extra=$($extra.Count), mismatches=$($mismatches.Count)"
}


# Independently decompile the actual master bank from the V7.4 preview.
New-Item -ItemType Directory -Path (Join-Path $bankStage 'content\sfx') -Force | Out-Null
Copy-Item -LiteralPath $payloadBankPath -Destination (Join-Path $bankStage 'content\sfx\master_bank.bank')
Copy-Item -LiteralPath (Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank') -Destination (Join-Path $bankStage 'content\sfx\master_bank.strings.bank')
$bankPackLog=Join-Path $target 'bank_only_pack.log'
& $ace pack $bankStage $bankOnly *> $bankPackLog
$bankPackCode=$LASTEXITCODE
if ($bankPackCode -ne 0) { if (Test-Path $bankPackLog) { Get-Content $bankPackLog -Tail 60 }; throw "Bank-only pack failed: exit $bankPackCode" }
$decompileLog=Join-Path $target 'bank_decompile.log'
& $ace fmod-decompile $bankOnly 'master_bank' $decompile *> $decompileLog
$decompileCode=$LASTEXITCODE
if ($decompileCode -ne 0) { if (Test-Path $decompileLog) { Get-Content $decompileLog -Tail 60 }; throw "V7.4 independent bank decompile failed: exit $decompileCode" }
$compiledIntPath=Join-Path (Join-Path $decompile 'metadata\Event') $intEventFile
$compiledExtPath=Join-Path (Join-Path $decompile 'metadata\Event') $extEventFile
$v73IntPath=Join-Path (Join-Path $v73Decompile 'metadata\Event') $intEventFile
$v73ExtPath=Join-Path (Join-Path $v73Decompile 'metadata\Event') $extEventFile
$v66IntPath=Join-Path (Join-Path $v66Decompile 'metadata\Event') $intEventFile
foreach ($p in @($compiledIntPath,$compiledExtPath,$v73IntPath,$v73ExtPath,$v66IntPath)) {
  if (-not (Test-Path $p)) { throw "Compiled bank event file missing: $p" }
}
$compiledIntDoc=Load-Doc $compiledIntPath
$compiledIntMap=Get-Map $compiledIntDoc
$compiledIntCurve=$compiledIntMap[$intCurveId]
$compiledIntRows=Get-Rows $compiledIntCurve $compiledIntMap
$v66IntDoc=Load-Doc $v66IntPath
$v66IntMap=Get-Map $v66IntDoc
$v66IntCurve=$v66IntMap[$intCurveId]
$v66IntRows=Get-Rows $v66IntCurve $v66IntMap
$compiledGate=@()
$previousDiff=$null
$compiledFailures=0
$compiledDirectionFailures=0
$compiledMaxAbsStep=0.0
for ($rpm=0;$rpm -le 15000;$rpm+=100) {
  $oldValue=Get-Eval $v66IntRows ([double]$rpm)
  $newValue=Get-Eval $compiledIntRows ([double]$rpm)
  $diff=$newValue-$oldValue
  $step=if ($null -eq $previousDiff) {0.0} else {$diff-$previousDiff}
  $stepOk=([Math]::Abs($step) -le 0.500001)
  $directionOk=if ($rpm -le 4200) { $step -le 0.000001 } else { $step -ge -0.000001 }
  if (-not $stepOk) { $compiledFailures++ }
  if (-not $directionOk) { $compiledDirectionFailures++ }
  if ([Math]::Abs($step) -gt $compiledMaxAbsStep) { $compiledMaxAbsStep=[Math]::Abs($step) }
  $pointOk=($stepOk -and $directionOk)
  $compiledGate+=,[pscustomobject]@{
    rpm=$rpm
    v6_6_compiled_db=[Math]::Round($oldValue,6)
    v7_4_compiled_db=[Math]::Round($newValue,6)
    v7_4_minus_v6_6_db=[Math]::Round($diff,6)
    step_since_previous_100rpm_db=[Math]::Round($step,6)
    abs_step_lte_0_5_db=$stepOk
    expected_direction=$directionOk
    result=$(if ($pointOk) {'PASS'} else {'FAIL'})
  }
  $previousDiff=$diff
}
$compiledGate | Export-Csv -LiteralPath (Join-Path $target 'compiled_INT_diff_vs_V6.6_every100RPM.csv') -NoTypeInformation -Encoding UTF8
if ($compiledFailures -ne 0 -or $compiledDirectionFailures -ne 0) { throw "Compiled INT gate failed: step=$compiledFailures direction=$compiledDirectionFailures max_step=$compiledMaxAbsStep" }
$expectedAnchors=@{'0'=0;'100'=0;'200'=-0.5;'300'=-1;'1100'=-5;'4200'=-5;'5500'=0;'15000'=0}
foreach ($rpmText in $expectedAnchors.Keys) {
  $r=$compiledGate | Where-Object { [int]$_.rpm -eq [int]$rpmText } | Select-Object -First 1
  if ($null -eq $r) { throw "Compiled INT anchor missing at $rpmText RPM." }
  $actual=[double]$r.v7_4_minus_v6_6_db
  if ([Math]::Abs($actual-[double]$expectedAnchors[$rpmText]) -gt 0.02) { throw "Compiled INT anchor mismatch at $rpmText RPM: $actual" }
}

# Confirm compiled EXT master and verify the only changed EXT object property.
$compiledExtDoc=Load-Doc $compiledExtPath
$compiledExtMap=Get-Map $compiledExtDoc
$compiledExtMaster=$compiledExtMap[$extMasterId]
if ($null -eq $compiledExtMaster -or [Math]::Abs([double](Get-Val $compiledExtMaster 'volume')-3.0) -gt 0.0001) { throw 'Compiled EXT master volume is not +3 dB.' }
$v73ExtDoc=Load-Doc $v73ExtPath
$v73ExtMap=Get-Map $v73ExtDoc
if ([Math]::Abs([double](Get-Val $v73ExtMap[$extMasterId] 'volume')-(-2.0)) -gt 0.0001) { throw 'V7.3 compiled EXT master baseline is not -2 dB.' }
$compiledExtAllowed=@{}
$compiledExtAllowed[$extMasterId]=@{properties=@('volume');relationships=@()}
Assert-OnlyEventObjectsChanged $v73ExtDoc $compiledExtDoc $compiledExtAllowed 'Compiled EXT'

# Other compiled event XML and EXT/Turbo/Backfire PCM assets must be identical.
$eventXmlComparison=@()
foreach ($f in Get-ChildItem (Join-Path $v73Decompile 'metadata\Event') -File) {
  if ($f.Name -in @($intEventFile,$extEventFile)) { continue }
  $other=Join-Path (Join-Path $decompile 'metadata\Event') $f.Name
  if (-not (Test-Path $other)) { throw "Compiled event disappeared: $($f.Name)" }
  $hOld=Get-Sha $f.FullName;$hNew=Get-Sha $other
  if ($hOld -ne $hNew) { throw "Compiled untouched event changed: $($f.Name)" }
  $eventXmlComparison+=,[pscustomobject]@{file=$f.Name;v7_3_sha256=$hOld;v7_4_sha256=$hNew;result='PASS'}
}
$eventXmlComparison | Export-Csv -LiteralPath (Join-Path $target 'compiled_untouched_event_xml.csv') -NoTypeInformation -Encoding UTF8
$pcmComparison=@()
$componentDirs=@('evo_cars_us_ferrari_sf_25_engine_ext','evo_cars_us_ferrari_sf_25_turbo','evo_cars_us_ferrari_sf_25_backfire')
foreach ($bucket in $componentDirs) {
  $oldRoot=Join-Path (Join-Path $v73Decompile 'assets\master_bank') $bucket
  $newRoot=Join-Path (Join-Path $decompile 'assets\master_bank') $bucket
  if (-not (Test-Path $oldRoot) -or -not (Test-Path $newRoot)) { throw "Compiled sample directory missing: $bucket" }
  $oldMap=Get-FileMap $oldRoot;$newMap=Get-FileMap $newRoot
  if ($oldMap.Count -ne $newMap.Count) { throw "Compiled PCM sample count changed for $bucket." }
  foreach ($rel in $oldMap.Keys) {
    if ($oldMap[$rel] -ne $newMap[$rel]) { throw "Compiled PCM sample changed: $bucket\$rel" }
    $pcmComparison+=,[pscustomobject]@{component=$bucket;file=$rel;sha256=$newMap[$rel];result='PASS'}
  }
}
$pcmComparison | Export-Csv -LiteralPath (Join-Path $target 'compiled_untouched_pcm_hashes.csv') -NoTypeInformation -Encoding UTF8

# Protect V7.3 input source and preview.
$sourceUnchanged=Assert-SourceUnchanged $base $sourceSnapshot
if ((Get-Sha $basePreview) -ne $basePreviewHash) { throw 'V7.3 preview package hash changed during V7.4 build.' }


# Write V7.4 manifest and Traditional Chinese verification report.
$packageHash=Get-Sha $preview
$bankHash=Get-Sha $payloadBankPath
$stringsHash=Get-Sha (Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank')
$manifest=[ordered]@{
  version='V7.4';base_version='V7.3';base_project=$base;base_preview_sha256=$basePreviewHash
  built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
  build_tool=$ace;aceconv_bank_vorbis='0.8'
  INT=[ordered]@{
    compiled_gate_comparison='V7.4 compiled bank minus V6.6 compiled bank'
    sample_range_rpm='0..15000';sample_interval_rpm=100;compiler_floor_db=-80
    source_anchors_db='0:-85;100:-85;200:-40.5;300:-1;400:-1.5;500:-2;600:-2.5;700:-3;800:-3.5;900:-4;1000:-4.5;1100:-5;4200:-5;5500:0'
    new_automation_points=9;total_master_curve_points=65
    compiled_gate_failures=$compiledFailures;compiled_direction_failures=$compiledDirectionFailures
    max_abs_step_db=[Math]::Round($compiledMaxAbsStep,9);step_limit_db=0.5
    sampled_points=$compiledGate.Count;result='PASS'
  }
  EXT=[ordered]@{
    target='EventMixerMaster.volume';v7_3_db=-2;v7_4_db=3;net_gain_db=5
    other_compiled_objects_unchanged=$true;result='PASS'
  }
  unchanged=[ordered]@{
    only_event_xml_changed=@($intName,$extName)
    all_other_source_event_xml_unchanged=$true
    other_compiled_event_xml_unchanged=$true
    engine_ext_turbo_backfire_pcm_unchanged=$true
    payload_files=$payloadMap.Count
    only_payload_file_changed='content/cars/us_ferrari_sf_25/sfx/master_bank.bank'
    strings_bank_sha256=$stringsHash
    strings_bank_matches_v7_3=($stringsHash -eq $baseStringsHash)
    transmission_and_gearbox_settings_inherited_from_v7_3=$true
  }
  check_car=[ordered]@{
    baseline_errors=$baseErrors;baseline_warnings=$baseWarnings
    v7_4_errors=$newErrors;v7_4_warnings=$newWarnings
    diagnostic_differences=$diagnosticDiff.Count
    baseline_exit_code=$baseCheckCode;preview_exit_code=$newCheckCode;result='PASS'
  }
  roundtrip=[ordered]@{
    payload_files=$payloadMap.Count;roundtrip_files=$roundMap.Count
    missing=$missing.Count;extra=$extra.Count;sha256_mismatches=$mismatches.Count;result='PASS'
  }
  independent_bank=[ordered]@{
    bank_only_package=$bankOnly;decompile_exit_code=$decompileCode
    compiled_master_volume_db=3;compiled_int_gate='PASS'
    engine_ext_turbo_backfire_pcm_files=$pcmComparison.Count
  }
  package=[ordered]@{path=$preview;bytes=(Get-Item -LiteralPath $preview).Length;sha256=$packageHash;master_bank_sha256=$bankHash}
  source_v7_3=[ordered]@{files=$sourceSnapshot.Count;unchanged_failures=$sourceUnchanged;timestamps_manually_modified=$false}
  installed=$false
}
$manifest | ConvertTo-Json -Depth 18 | Set-Content -LiteralPath (Join-Path $target 'V7.4_manifest.json') -Encoding UTF8
$reportLines=@(
'# Ferrari SF-25 Sound Edition V7.4 驗證報告'
''
'日期：2026-12-12（Asia/Taipei）'
'基底：V7.3 專案與 V7.3 preview。'
'建置：ACECM aceconv，ACECONV_BANK_VORBIS=0.8。'
'狀態：Preview 已建置；未安裝，未進行遊戲內聽感測試。'
''
'## V7.3 INT 編譯低轉兩個例外的原因'
''
'V7.3 的 INT master volume automation 在來源 XML 中，0 RPM 與 100 RPM 都設為 -85 dB。ACEconv 編譯 bank 時會將低於 -80 dB 的音量節點限制在 -80 dB。V7.3 的這兩個節點因此與 V6.6 編譯 bank 一樣變成 -80 dB，但 300 RPM 已是 -5 dB。'
''
'以 V6.6 編譯 bank 為基準，200 RPM 的 V7.3 差值變成 -2.5 dB，300 RPM 差值變成 -5 dB，因此 100 RPM 間的差值步進各為 -2.5 dB。原本的 0–15000 RPM 編譯差值 gate 在 200 與 300 RPM 兩點失敗；300 RPM 以上的 gate 通過。來源 XML 的 gate 無法捕捉編譯器的 -80 dB 限制，這就是兩份結果不一致的原因。'
''
'## V7.4 INT 修正'
''
'保留 0/100 RPM 來源值 -85 dB（編譯後為 -80 dB），新增與調整低轉節點，讓編譯 bank 相對 V6.6 的差值每 100 RPM 逐步變化 -0.5 dB：200 RPM -0.5 dB、300 RPM -1.0 dB、400 RPM -1.5 dB，依此類推至 1100 RPM -5.0 dB。1100–4200 RPM 維持 -5 dB，4200–5500 RPM 沿用 V7.3 原有 taper 回到 0 dB。'
''
'V7.4 從 preview 內抽出實際 master_bank.bank，獨立反編譯後，與 V6.6 實際編譯 bank 的 INT 曲線逐 100 RPM 比對 0–15000 RPM。每點檢查絕對差值步進不超過 0.5 dB，且低轉段單調不增、高轉 taper 單調不減。完整表格見 compiled_INT_diff_vs_V6.6_every100RPM.csv。'
''
'## V7.4 EXT 修正'
''
'EXT EventMixerMaster.volume 從 -2 dB 改為 +3 dB，固定增益淨增加 +5 dB。獨立反編譯 V7.4 preview 內的 bank 後，確認編譯結果為 +3 dB；EXT event 內其他物件、屬性與關係均與 V7.3 相同。'
''
'## 其餘內容保留'
''
'相較 V7.3，來源 Event XML 僅 INT 與 EXT 兩份檔案有變化。其他編譯 Event XML、engine_ext／turbo／backfire 解碼 PCM 樣本均逐檔比對相同。封裝 payload 僅 master_bank.bank 改變；master_bank.strings.bank 雜湊相同。V7.3 的 Transmission、Gearbox 與其餘設定沿用。'
''
'## 封裝與驗證'
''
'- aceconv Vorbis quality：0.8'
'- check-car：V7.3 基準與 V7.4 均為 32 errors / 5 warnings；診斷差異 0。該版本工具對此基準回傳 exit code 2，基準與 V7.4 相同。'
'- package roundtrip：516 檔案；缺少 0、額外 0、SHA-256 不符 0。'
'- V7.3 來源專案全部檔案雜湊、大小與 UTC 時間戳保持不變。'
'- 不安裝 V7.4；不宣稱遊戲內執行或聽感驗證完成。'
)
$reportLines -join [Environment]::NewLine | Set-Content -LiteralPath (Join-Path $target 'V7.4_verified_report_zh-TW.md') -Encoding UTF8
@(
  'Ferrari SF-25 Sound Edition V7.4 preview'
  ('Base project: '+$base)
  ('Preview: '+$preview)
  ('Preview SHA-256: '+$packageHash)
  'INT compiled bank gate: PASS; 151/151 points, 0-15000 RPM, 100 RPM interval, max abs step <= 0.5 dB.'
  ('INT max abs compiled diff step: '+[Math]::Round($compiledMaxAbsStep,6)+' dB')
  'EXT EventMixerMaster.volume: -2 dB -> +3 dB (+5 dB).'
  'Other compiled event XML: unchanged.'
  ('EXT/Turbo/Backfire decoded PCM files unchanged: '+$pcmComparison.Count)
  'V7.3 Transmission/Gearbox settings and all other settings inherited.'
  ('aceconv: '+$ace+'; ACECONV_BANK_VORBIS=0.8')
  ('check-car: baseline '+$baseErrors+'/'+$baseWarnings+'; V7.4 '+$newErrors+'/'+$newWarnings+'; diagnostic diff '+$diagnosticDiff.Count)
  ('roundtrip: '+$roundMap.Count+' files; missing 0; extra 0; hash mismatches 0')
  'Installed: false'
  'Filesystem timestamps were not manually modified.'
) | Set-Content -LiteralPath (Join-Path $target 'build_log.txt') -Encoding UTF8
$roundtripReport=[ordered]@{result='PASS';package=$preview;package_sha256=$packageHash;files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;aceconv_vorbis='0.8'}
$roundtripReport | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $target 'roundtrip_report.json') -Encoding UTF8

$archiveNames=@(
  (Split-Path -Leaf $preview),'master_bank.bank','master_bank.strings.bank',
  'V7.4_manifest.json','V7.4_verified_report_zh-TW.md','build_log.txt',
  'compiled_INT_diff_vs_V6.6_every100RPM.csv','event_scope_hashes.csv','payload_file_hashes.csv',
  'compiled_untouched_event_xml.csv','compiled_untouched_pcm_hashes.csv',
  'check-car_baseline_v7_3.txt','check-car_v7_4.txt','check-car_diff.txt','roundtrip_report.json',
  'fmodbank_build.log','pack.log','unpack.log','bank_only_pack.log','bank_decompile.log',
  'build_sf25_audiofix_v7_4.ps1'
)
New-Item -ItemType Directory -Path $archive | Out-Null
foreach ($name in $archiveNames) {
  $srcPath=if ($name -eq (Split-Path -Leaf $preview)) { $preview }
    elseif ($name -eq 'master_bank.bank') { $payloadBankPath }
    elseif ($name -eq 'master_bank.strings.bank') { Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank' }
    elseif ($name -eq 'build_sf25_audiofix_v7_4.ps1') { Join-Path $work 'build_sf25_audiofix_v7_4.ps1' }
    else { Join-Path $target $name }
  if (-not (Test-Path -LiteralPath $srcPath)) { throw "Archive source missing: $srcPath" }
  Copy-Item -LiteralPath $srcPath -Destination $archive
}
$archiveFiles=@()
foreach ($f in Get-ChildItem -LiteralPath $archive -File | Sort-Object Name) {
  $archiveFiles+=,[pscustomobject]@{file=$f.Name;bytes=$f.Length;sha256=(Get-Sha $f.FullName)}
}
[ordered]@{
  version='V7.4';archive_path=$archive
  created_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
  package_sha256=$packageHash;files=$archiveFiles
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
    $expected=$Matches[1].ToUpperInvariant();$fileName=$Matches[2];$path=Join-Path $archive $fileName
    if (-not (Test-Path -LiteralPath $path) -or (Get-Sha $path) -ne $expected) { $sumFailures+=$fileName }
  } else { $sumFailures+=('invalid_line:'+ $line) }
}
if ($sumFailures.Count -ne 0) { throw "Archive SHA256 verification failed: $($sumFailures -join ', ')" }
$sourceUnchangedFinal=Assert-SourceUnchanged $base $sourceSnapshot
Write-Output '--- V7.4 BUILD VERIFIED ---'
Write-Output "PROJECT=$target"
Write-Output "PREVIEW=$preview"
Write-Output "PACKAGE_BYTES=$((Get-Item -LiteralPath $preview).Length)"
Write-Output "PACKAGE_SHA256=$packageHash"
Write-Output "MASTER_BANK_SHA256=$bankHash"
Write-Output "STRINGS_BANK_SHA256=$stringsHash"
Write-Output "INT_COMPILED_GATE=PASS POINTS=$($compiledGate.Count) FAILURES=0 DIRECTION_FAILURES=0 MAX_ABS_STEP=$([Math]::Round($compiledMaxAbsStep,6))"
Write-Output 'EXT_COMPILED_MASTER_VOLUME=+3dB NET_CHANGE=+5dB'
Write-Output "CHECK_CAR_BASELINE=$baseErrors/$baseWarnings V7_4=$newErrors/$newWarnings DIFF=$($diagnosticDiff.Count)"
Write-Output "ROUNDTRIP=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"
Write-Output "UNCHANGED_COMPILED_PCM=$($pcmComparison.Count) UNCHANGED_OTHER_EVENTS=$($eventXmlComparison.Count)"
Write-Output "V7_3_SOURCE_FILES=$($sourceSnapshot.Count) UNCHANGED=$sourceUnchangedFinal"
Write-Output "ARCHIVE=$archive FILES=$((Get-ChildItem -LiteralPath $archive -File).Count) SHA256SUMS=$($sumLines.Count) VERIFIED=PASS"
Write-Output 'INSTALLED=FALSE'



