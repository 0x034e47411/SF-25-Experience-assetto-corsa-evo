$ErrorActionPreference = 'Stop'
$culture = [Globalization.CultureInfo]::InvariantCulture
$workDir = Join-Path (Get-Location) 'work'
$scriptPath = Join-Path $workDir 'build_sf25_audiofix_v7_1.ps1'
$source = Join-Path $workDir 'sf25_audiofix_v6_6_project'
$target = Join-Path $workDir 'sf25_audiofix_v7_1_project'
$preview = Join-Path $workDir 'SF25_Experience_audiofix_v7_1_preview.kspkg'
$fmodOut = Join-Path $workDir 'sf25_audiofix_v7_1_fmodbank'
$roundtrip = Join-Path $workDir 'sf25_audiofix_v7_1_roundtrip'
$archiveDir = 'D:\SF-25 Experience\versions\V7.1'
$basePackage = 'D:\SF-25 Experience\versions\V6.6\SF25_Experience_audiofix_v6_6_preview_rebuilt.kspkg'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$txRel = 'metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$intRel = 'metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
$speedPresetRel = 'metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
$txParamGuid = '{16d083f2-76f7-4605-b2eb-52bdd8f44b31}'
$rpmsParamGuid = '{fb45dd54-50fe-4584-971e-f20d769979d5}'
$intMasterGuid = '{a89e70be-69ba-421a-bf68-e7449fb0b5c0}'
$intMasterAutomatorGuid = '{89aae015-5e6d-4439-bbbe-4a1cb47e74a7}'
$intMasterCurveGuid = '{d5c4630c-c4ce-46df-b0cc-8da8604d1dee}'
foreach($p in @($source,$basePackage,$ace)){if(-not(Test-Path -LiteralPath $p)){throw "Required source missing: $p"}}
foreach($p in @($preview,$fmodOut,$roundtrip,$archiveDir)){if(Test-Path -LiteralPath $p){throw "Refusing to overwrite existing output: $p"}}

function Get-Val([System.Xml.XmlElement]$Obj,[string]$Name){
  $n=$Obj.SelectSingleNode("property[@name='$Name']/value")
  if($null -eq $n){return $null}; return [string]$n.InnerText
}
function Set-Val([System.Xml.XmlElement]$Obj,[string]$Name,[string]$Value){
  $n=$Obj.SelectSingleNode("property[@name='$Name']/value")
  if($null -eq $n){throw "Missing property $Name on $($Obj.GetAttribute('id'))"}; $n.InnerText=$Value
}
function Save-Doc([System.Xml.XmlDocument]$Doc,[string]$Path){
  $s=New-Object System.Xml.XmlWriterSettings
  $s.Encoding=New-Object System.Text.UTF8Encoding($false); $s.Indent=$false
  $s.NewLineHandling=[System.Xml.NewLineHandling]::None
  $w=[System.Xml.XmlWriter]::Create($Path,$s)
  try{$Doc.Save($w)}finally{$w.Dispose()}
}
function New-Map([System.Xml.XmlDocument]$Doc){
  $m=@{}; foreach($o in $Doc.DocumentElement.SelectNodes('object')){$m[[string]$o.GetAttribute('id')]=$o}; return ,$m
}
function Get-Rows([System.Xml.XmlElement]$Curve,[hashtable]$Map){
  $rel=$Curve.SelectSingleNode("relationship[@name='automationPoints']")
  if($null -eq $rel){throw "Curve missing points: $($Curve.GetAttribute('id'))"}
  $r=@()
  foreach($d in $rel.SelectNodes('destination')){
    $id=[string]$d.InnerText; $p=$Map[$id]; if($null -eq $p){throw "Missing point $id"}
    $r+=,[pscustomobject]@{Id=$id;Position=[double]::Parse((Get-Val $p 'position'),$culture);Value=[double]::Parse((Get-Val $p 'value'),$culture);Node=$p}
  }
  return $r | Sort-Object Position
}
function Get-Eval([object[]]$Rows,[double]$X){
  $r=@($Rows | Sort-Object Position); if($r.Count -eq 0){throw 'Empty automation curve'}
  foreach($p in $r){if([Math]::Abs($p.Position-$X) -lt 0.000001){return [double]$p.Value}}
  if($X -le $r[0].Position){return [double]$r[0].Value}
  if($X -ge $r[-1].Position){return [double]$r[-1].Value}
  for($i=0;$i -lt $r.Count-1;$i++){
    $a=$r[$i];$b=$r[$i+1]
    if($a.Position -lt $X -and $b.Position -gt $X){$t=($X-$a.Position)/($b.Position-$a.Position);return ([double]$a.Value+(([double]$b.Value-[double]$a.Value)*$t))}
  }
  throw "Interpolation failed at $X"
}
function Add-Point([System.Xml.XmlDocument]$Doc,[System.Xml.XmlElement]$Rel,[double]$X,[double]$Y,[hashtable]$Map){
  $id='{'+[guid]::NewGuid().ToString()+'}'
  $o=$Doc.CreateElement('object');$o.SetAttribute('class','AutomationPoint');$o.SetAttribute('id',$id)
  foreach($pair in @(@('position',$X),@('value',$Y))){
    $prop=$Doc.CreateElement('property');$prop.SetAttribute('name',[string]$pair[0])
    $val=$Doc.CreateElement('value');$val.InnerText=([double]$pair[1]).ToString('G9',$culture)
    [void]$prop.AppendChild($val);[void]$o.AppendChild($prop)
  }
  [void]$Doc.DocumentElement.AppendChild($o);$Map[$id]=$o
  $d=$Doc.CreateElement('destination');$d.InnerText=$id;[void]$Rel.AppendChild($d)
}
function Sort-Points([System.Xml.XmlElement]$Rel,[hashtable]$Map){
  $r=@();foreach($d in $Rel.SelectNodes('destination')){
    $id=[string]$d.InnerText;$p=$Map[$id];if($null -eq $p){throw "Missing point $id"}
    $r+=,[pscustomobject]@{Id=$id;X=[double]::Parse((Get-Val $p 'position'),$culture)}
  }
  $ordered=@($r|Sort-Object X)
  foreach($d in @($Rel.SelectNodes('destination'))){[void]$Rel.RemoveChild($d)}
  foreach($p in $ordered){$d=$Rel.OwnerDocument.CreateElement('destination');$d.InnerText=$p.Id;[void]$Rel.AppendChild($d)}
}
function Get-Sha([string]$Path){return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash}
function Get-FileMap([string]$Root){
  $m=@{};foreach($f in Get-ChildItem -LiteralPath $Root -File -Recurse){
    $rel=$f.FullName.Substring($Root.TrimEnd('\').Length).TrimStart('\');$m[$rel]=Get-Sha $f.FullName
  };return ,$m
}
function Get-EngineOffset([double]$Rpm){
  if($Rpm -le 4200){return -5.0};if($Rpm -ge 4700){return 0.0}
  return (-5.0*(1.0-(($Rpm-4200.0)/500.0)))
}
function Fmt([double]$N){return $N.ToString('G9',$culture)}

# Capture V6.6 source timestamps/hashes. No source timestamp will be set or rewritten.
$stampPaths=@((Join-Path $source $txRel),(Join-Path $source $intRel),(Join-Path $source $speedPresetRel),$basePackage)
$sourceBefore=@()
foreach($p in $stampPaths){$i=Get-Item -LiteralPath $p;$sourceBefore+=,[pscustomobject]@{Path=$p;Utc=$i.LastWriteTimeUtc.ToString('o');Bytes=$i.Length;Sha256=(Get-Sha $p)}}
$payloadBase=Join-Path $source '_package_payload'
if(@(Get-ChildItem -LiteralPath $payloadBase -File -Recurse).Count -ne 516){throw 'V6.6 payload must contain 516 files'}
if(-not(Test-Path -LiteralPath $target)){Copy-Item -LiteralPath $source -Destination $target -Recurse}else{Write-Output 'Using the preverified V6.6-identical V7.1 workspace copy.'}

# A) Shift all 311 drivetrain_speed automation curves +30 on X.
$baseTx=New-Object System.Xml.XmlDocument;$baseTx.PreserveWhitespace=$true;$baseTx.Load((Join-Path $source $txRel))
$tx=New-Object System.Xml.XmlDocument;$tx.PreserveWhitespace=$true;$tx.Load((Join-Path $target $txRel))
$baseTxMap=New-Map $baseTx;$txMap=New-Map $tx
$allSpeedIds=New-Object 'System.Collections.Generic.HashSet[string]'
$volIds=New-Object 'System.Collections.Generic.HashSet[string]'
$propertyCounts=@{}
foreach($a in $tx.DocumentElement.SelectNodes('object[@class="Automator"]')){
  $property=Get-Val $a 'nameOfPropertyBeingAutomated';$ar=$a.SelectSingleNode("relationship[@name='automationCurves']")
  if($null -eq $ar){continue}
  foreach($d in $ar.SelectNodes('destination')){
    $cid=[string]$d.InnerText;$c=$txMap[$cid];if($null -eq $c -or $c.GetAttribute('class') -ne 'AutomationCurve'){continue}
    $pd=$c.SelectSingleNode("relationship[@name='parameter']/destination")
    if($null -eq $pd -or [string]$pd.InnerText -ne $txParamGuid){continue}
    [void]$allSpeedIds.Add($cid)
    if(!$propertyCounts.ContainsKey($property)){$propertyCounts[$property]=0};$propertyCounts[$property]++
    if($property -eq 'volume'){[void]$volIds.Add($cid)}
  }
}
if($allSpeedIds.Count -ne 311 -or $volIds.Count -ne 161 -or $propertyCounts['pitch'] -ne 150){throw "Unexpected Transmission curves: all=$($allSpeedIds.Count), volume=$($volIds.Count), pitch=$($propertyCounts['pitch'])"}
$shiftedPoints=0;$mutedPoints=0;$addedAnchors=0
foreach($cid in $allSpeedIds){
  $c=$txMap[$cid];$rel=$c.SelectSingleNode("relationship[@name='automationPoints']")
  $joinValue=-80.0
  if($volIds.Contains($cid)){$baseRowsForRamp=@(Get-Rows $baseTxMap[$cid] $baseTxMap);$joinValue=Get-Eval $baseRowsForRamp 70.0}
  foreach($d in @($rel.SelectNodes('destination'))){
    $p=$txMap[[string]$d.InnerText];$newX=[double]::Parse((Get-Val $p 'position'),$culture)+30.0
    Set-Val $p 'position' (Fmt $newX);$shiftedPoints++
    if($volIds.Contains($cid)){
      if($newX -le 90.000001){Set-Val $p 'value' '-80';$mutedPoints++}
      elseif($newX -lt 100.0){$rampValue=-80.0+(($newX-90.0)/10.0)*($joinValue+80.0);Set-Val $p 'value' (Fmt $rampValue)}
    }
  }
  if($volIds.Contains($cid)){
    $baseRows=@(Get-Rows $baseTxMap[$cid] $baseTxMap);$joinValue=Get-Eval $baseRows 70.0
    foreach($anchor in @(@(0.0,-80.0),@(90.0,-80.0),@(100.0,$joinValue))){
      $rows=@(Get-Rows $c $txMap);$existing=@($rows|Where-Object{[Math]::Abs($_.Position-[double]$anchor[0]) -lt 0.000001})
      if($existing.Count -gt 1){throw "Duplicate Transmission anchor $($anchor[0]) in $cid"}
      if($existing.Count -eq 0){Add-Point $tx $rel ([double]$anchor[0]) ([double]$anchor[1]) $txMap;$addedAnchors++}
      else{Set-Val $existing[0].Node 'value' (Fmt ([double]$anchor[1]))}
    }
    Sort-Points $rel $txMap
  }
}
$speedPreset=Join-Path $target $speedPresetRel
$sp=New-Object System.Xml.XmlDocument;$sp.PreserveWhitespace=$true;$sp.Load($speedPreset)
$gp=$sp.SelectSingleNode("/objects/object[@id='$txParamGuid']")
$oldMin=[double](Get-Val $gp 'minimum');$oldMax=[double](Get-Val $gp 'maximum');$initial=[double](Get-Val $gp 'initialValue')
Set-Val $gp 'minimum' '0';Set-Val $gp 'maximum' '390';Save-Doc $sp $speedPreset
$txMixer=$txMap['{a274aa75-9c10-4674-9a36-767c27d86239}'];$oldMixer=[double](Get-Val $txMixer 'volume')
Set-Val $txMixer 'volume' '-0.5';Save-Doc $tx (Join-Path $target $txRel)

# Full Transmission gate: 13 speeds x 161 volume curves, including the 90-100 ramp midpoint.
$gateSpeeds=@(0,30,60,89,90,95,100,120,150,200,300,390,400)
$txGate=@();$txGateMaxError=0.0;$txGateFailures=0
foreach($speed in $gateSpeeds){
  $actuals=@();$errors=@();$failed=0
  foreach($cid in $volIds){
    $baseRows=@(Get-Rows $baseTxMap[$cid] $baseTxMap)
    $newRows=@(Get-Rows $txMap[$cid] $txMap)
    if($speed -le 90){$expected=-80.0}
    elseif($speed -eq 95){$join=Get-Eval $baseRows 70.0;$expected=(-80.0+(($join+80.0)*0.5))}
    else{$baseX=[Math]::Max($oldMin,[Math]::Min($oldMax,([double]$speed-30.0)));$expected=Get-Eval $baseRows $baseX}
    $actual=Get-Eval $newRows ([double]$speed);$err=[Math]::Abs($actual-$expected)
    if($err -gt $txGateMaxError){$txGateMaxError=$err}
    if($err -gt 0.1){$failed++}
    $actuals+=,$actual;$errors+=,$err
  }
  if($failed -gt 0){$txGateFailures+=$failed}
  $txGate+=,[pscustomobject]@{speed=$speed;curves=$volIds.Count;expected=if($speed -le 90){'-80 dB'}elseif($speed -eq 95){'90-100 linear ramp'}else{'V6.6(speed-30; clamp 60-360)'};actual_min_db=[Math]::Round(($actuals|Measure-Object -Minimum).Minimum,4);actual_max_db=[Math]::Round(($actuals|Measure-Object -Maximum).Maximum,4);max_abs_error_db=[Math]::Round(($errors|Measure-Object -Maximum).Maximum,6);failed_curves=$failed;result=if($failed -eq 0){'PASS'}else{'FAIL'}}
}
if($txGateFailures -ne 0){throw "STOP: Transmission gate failed: $txGateFailures curve samples, max error $txGateMaxError dB"}

# Verify that every original point was shifted +30 and every non-target curve was preserved.
$txStructureErrors=0
foreach($cid in $allSpeedIds){
  $baseRows=@(Get-Rows $baseTxMap[$cid] $baseTxMap);$newRows=@(Get-Rows $txMap[$cid] $txMap)
  foreach($bp in $baseRows){
    $found=@($newRows|Where-Object Id -eq $bp.Id)
    if($found.Count -ne 1){$txStructureErrors++;continue}
    $expectedX=$bp.Position+30.0
    if([Math]::Abs($found[0].Position-$expectedX) -gt 0.0001){$txStructureErrors++}
    $expectedValue=$bp.Value
    if($volIds.Contains($cid)){
      if($expectedX -le 90.000001){$expectedValue=-80.0}
      elseif($expectedX -lt 100.0){$join=Get-Eval $baseRows 70.0;$expectedValue=-80.0+(($expectedX-90.0)/10.0)*($join+80.0)}
    }
    if([Math]::Abs($found[0].Value-$expectedValue) -gt 0.0001){$txStructureErrors++}
  }
}
if($txStructureErrors -ne 0){throw "Transmission curve mapping failed: $txStructureErrors differences"}
$txGatePath=Join-Path $target 'transmission_gate_table.csv'
$txGate|Export-Csv -LiteralPath $txGatePath -NoTypeInformation -Encoding UTF8

# B) Apply -5 dB to the actual engine_int EventMixerMaster RPM curve.
$baseInt=New-Object System.Xml.XmlDocument;$baseInt.PreserveWhitespace=$true;$baseInt.Load((Join-Path $source $intRel))
$int=New-Object System.Xml.XmlDocument;$int.PreserveWhitespace=$true;$int.Load((Join-Path $target $intRel))
$baseIntMap=New-Map $baseInt;$intMap=New-Map $int
$master=$intMap[$intMasterGuid]
if($null -eq $master -or $master.GetAttribute('class') -ne 'EventMixerMaster'){throw 'engine_int EventMixerMaster not found'}
$automators=@($master.SelectNodes("relationship[@name='automators']/destination")|ForEach-Object{[string]$_.InnerText})
if($automators.Count -ne 1 -or $automators[0] -ne $intMasterAutomatorGuid){throw "Unexpected EventMixerMaster automator IDs: $($automators -join ',')"}
$masterAutomator=$intMap[$intMasterAutomatorGuid]
if((Get-Val $masterAutomator 'nameOfPropertyBeingAutomated') -ne 'volume'){throw 'EventMixerMaster automator is not volume'}
$masterCurves=@($masterAutomator.SelectNodes("relationship[@name='automationCurves']/destination")|ForEach-Object{[string]$_.InnerText})
if($masterCurves.Count -ne 1 -or $masterCurves[0] -ne $intMasterCurveGuid){throw "Unexpected EventMixerMaster curves: $($masterCurves -join ',')"}
$baseMasterCurve=$baseIntMap[$intMasterCurveGuid];$masterCurve=$intMap[$intMasterCurveGuid]
$curveParam=[string]$masterCurve.SelectSingleNode("relationship[@name='parameter']/destination").InnerText
if($curveParam -ne $rpmsParamGuid){throw 'EventMixerMaster volume curve is not tied to rpms'}
$baseMasterRows=@(Get-Rows $baseMasterCurve $baseIntMap)
$masterRel=$masterCurve.SelectSingleNode("relationship[@name='automationPoints']")
$adjustedMasterPoints=0
foreach($p in $baseMasterRows){
  $newValue=$p.Value+(Get-EngineOffset $p.Position)
  Set-Val $intMap[$p.Id] 'value' (Fmt $newValue);$adjustedMasterPoints++
}
$addedMasterPoints=0
foreach($rpm in @(4200.0,4700.0)){
  $baseValue=Get-Eval $baseMasterRows $rpm
  $newValue=$baseValue+(Get-EngineOffset $rpm)
  $rowsNow=@(Get-Rows $masterCurve $intMap)
  $existing=@($rowsNow|Where-Object{[Math]::Abs($_.Position-$rpm) -lt 0.000001})
  if($existing.Count -gt 1){throw "Duplicate EventMixerMaster point at $rpm"}
  if($existing.Count -eq 0){Add-Point $int $masterRel $rpm $newValue $intMap;$addedMasterPoints++}
  else{Set-Val $existing[0].Node 'value' (Fmt $newValue)}
}
Sort-Points $masterRel $intMap
Save-Doc $int (Join-Path $target $intRel)

# Evaluate every 100 RPM against V6.6. No 0.00 dB section is allowed before 4700 RPM.
$intGate=@();$intGateFailures=0;$maxStep=0.0;$previousDiff=$null
$newInt=New-Object System.Xml.XmlDocument;$newInt.PreserveWhitespace=$true;$newInt.Load((Join-Path $target $intRel))
$newIntMap=New-Map $newInt
$baseMasterRows=@(Get-Rows $baseIntMap[$intMasterCurveGuid] $baseIntMap)
$newMasterRows=@(Get-Rows $newIntMap[$intMasterCurveGuid] $newIntMap)
for($rpm=0;$rpm -le 25000;$rpm+=100){
  $baseValue=Get-Eval $baseMasterRows ([double]$rpm)
  $newValue=Get-Eval $newMasterRows ([double]$rpm)
  $diff=$newValue-$baseValue;$expected=Get-EngineOffset ([double]$rpm)
  $error=[Math]::Abs($diff-$expected)
  $step=if($null -eq $previousDiff){0.0}else{[Math]::Abs($diff-$previousDiff)}
  if($step -gt $maxStep){$maxStep=$step}
  $pass=($error -le 0.1 -and $step -le 1.000001)
  if($rpm -le 4200 -and [Math]::Abs($diff+5.0) -gt 0.1){$pass=$false}
  if($rpm -ge 4700 -and [Math]::Abs($diff) -gt 0.1){$pass=$false}
  if($rpm -lt 4700 -and [Math]::Abs($newValue) -lt 0.000001){$pass=$false}
  if(!$pass){$intGateFailures++}
  $intGate+=,[pscustomobject]@{rpm=$rpm;v6_6_event_master_db=[Math]::Round($baseValue,6);v7_1_event_master_db=[Math]::Round($newValue,6);diff_db=[Math]::Round($diff,6);expected_diff_db=[Math]::Round($expected,6);step_db=[Math]::Round($step,6);result=if($pass){'PASS'}else{'FAIL'}}
  $previousDiff=$diff
}
$zeroBeforeEnd=@($newMasterRows|Where-Object{$_.Position -lt 4700.0 -and [Math]::Abs($_.Value) -lt 0.000001})
$endAnchor=@($newMasterRows|Where-Object{[Math]::Abs($_.Position-4700.0) -lt 0.000001})
if($intGateFailures -ne 0){throw "STOP: engine_int gate failed: $intGateFailures samples"}
if($maxStep -gt 1.000001){throw "STOP: engine_int per-100-RPM step=$maxStep dB exceeds 1 dB"}
if($zeroBeforeEnd.Count -gt 0){throw "STOP: engine_int contains $($zeroBeforeEnd.Count) 0.00 dB point(s) before 4700 RPM"}
if($endAnchor.Count -ne 1 -or [Math]::Abs($endAnchor[0].Value) -gt 0.0001){throw 'STOP: 4700 RPM return-to-baseline anchor invalid'}
$intGatePath=Join-Path $target 'engine_int_gate_every100.csv'
$intGate|Export-Csv -LiteralPath $intGatePath -NoTypeInformation -Encoding UTF8

# Prove the requested neighbouring events are unchanged byte-for-byte.
$untouched=@(
  'metadata\Event\{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml',
  'metadata\Event\{bb5ce742-b4ee-41bf-b46e-32ec99f74d92}.xml',
  'metadata\Event\{6b65983c-fc2f-4bfa-ad3f-cec8e7125c0c}.xml',
  'metadata\Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
)
$untouchedHashes=@()
foreach($rel in $untouched){
  $a=Get-Sha (Join-Path $source $rel);$b=Get-Sha (Join-Path $target $rel)
  if($a -ne $b){throw "Untouched event changed: $rel"}
  $untouchedHashes+=,[pscustomobject]@{path=$rel;sha256=$b;matches_v6_6=$true}
}
# Make sure no source/archive file timestamp, size, or hash has changed.
$sourceAfter=@()
foreach($before in $sourceBefore){
  $i=Get-Item -LiteralPath $before.Path;$h=Get-Sha $before.Path
  if($i.LastWriteTimeUtc.ToString('o') -ne $before.Utc -or $i.Length -ne $before.Bytes -or $h -ne $before.Sha256){throw "V6.6 source changed: $($before.Path)"}
  $sourceAfter+=,[pscustomobject]@{path=$before.Path;last_write_time_utc=$before.Utc;sha256=$h;unchanged=$true}
}
# Both acoustic gates have passed. Package creation is permitted from this point.
$changes=[ordered]@{
  version='V7.1';base_version='V6.6';date=(Get-Date -Format 'yyyy-MM-dd')
  transmission=[ordered]@{event_guid='{f1a4c148-e104-496d-ab2a-3fd4101b3372}';parameter='drivetrain_speed';range_before="$oldMin-$oldMax";range_after='0-390';initial_value=$initial;all_curves_shifted=$allSpeedIds.Count;volume_curves=$volIds.Count;pitch_curves=$propertyCounts['pitch'];original_points_shifted=$shiftedPoints;volume_points_muted=$mutedPoints;volume_anchor_points_added=$addedAnchors;mixer_input_before_db=$oldMixer;mixer_input_after_db=-0.5;gate_speeds=$gateSpeeds;gate_max_error_db=$txGateMaxError;gate_failures=$txGateFailures;gate='PASS'}
  engine_int=[ordered]@{target='EventMixerMaster.volume';curve_guid=$intMasterCurveGuid;parameter='rpms';existing_points_adjusted=$adjustedMasterPoints;points_added=$addedMasterPoints;flat_region='0-4200 RPM at -5 dB';taper='4200-4700 RPM linear recovery';gate_samples=$intGate.Count;max_step_db=$maxStep;zero_db_points_before_4700=$zeroBeforeEnd.Count;gate='PASS'}
  untouched_events=$untouchedHashes;v6_6_sources_unchanged=$sourceAfter;installed=$false;runtime_auditioned=$false
}
$changesPath=Join-Path $target 'audiofix_v7_1_changes.json'
$changes|ConvertTo-Json -Depth 12|Set-Content -LiteralPath $changesPath -Encoding UTF8

# Build the FMOD bank only after both static gates have passed.
New-Item -ItemType Directory -Path $fmodOut | Out-Null
$fmodLog=Join-Path $target 'fmodbank_build.log'
$hadVorbis=Test-Path Env:ACECONV_BANK_VORBIS;$oldVorbis=$env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS='0.8'
try{& $ace fmodbank $target $fmodOut *> $fmodLog;$fmodCode=$LASTEXITCODE}
finally{if($hadVorbis){$env:ACECONV_BANK_VORBIS=$oldVorbis}else{Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue}}
if($fmodCode -ne 0){Get-Content $fmodLog -Tail 60;throw "aceconv fmodbank failed: exit $fmodCode"}
$builtBank=Get-ChildItem -LiteralPath $fmodOut -File -Recurse|Where-Object Name -eq 'master_bank_template.bank'|Select-Object -First 1
$builtStrings=Get-ChildItem -LiteralPath $fmodOut -File -Recurse|Where-Object Name -eq 'master_bank_template.strings.bank'|Select-Object -First 1
if($null -eq $builtBank -or $builtBank.Length -le 0){throw 'Generated master_bank.bank missing or empty'}
if($null -eq $builtStrings -or $builtStrings.Length -le 0){throw 'Generated master_bank.strings.bank missing or empty'}
$basePayloadFiles=@(Get-ChildItem -LiteralPath $payloadBase -File -Recurse)
$baseStringFiles=@($basePayloadFiles|Where-Object Name -eq 'master_bank.strings.bank')
$baseBankFiles=@($basePayloadFiles|Where-Object Name -eq 'master_bank.bank')
if($baseStringFiles.Count -ne 1 -or $baseBankFiles.Count -ne 1){throw 'V6.6 payload must have one master bank and one strings bank'}
# The packaged strings bank is the curated V6.6 payload bank; the FMOD project emits a separate template strings bank.
# Keep the V6.6 payload strings byte-for-byte and record both hashes independently.
$templateStringsHash=Get-Sha $builtStrings.FullName
$baseStringsHash=Get-Sha $baseStringFiles[0].FullName
$stringsHash=$baseStringsHash
$bankRel=$baseBankFiles[0].FullName.Substring($payloadBase.TrimEnd('\').Length).TrimStart('\')
$newBankPath=Join-Path (Join-Path $target '_package_payload') $bankRel
Copy-Item -LiteralPath $builtBank.FullName -Destination $newBankPath -Force
$payloadNew=Join-Path $target '_package_payload'
$basePayloadMap=Get-FileMap $payloadBase;$newPayloadMap=Get-FileMap $payloadNew
$payloadChanged=@()
foreach($k in $basePayloadMap.Keys){if(!$newPayloadMap.ContainsKey($k) -or $newPayloadMap[$k] -ne $basePayloadMap[$k]){$payloadChanged+=,$k}}
$payloadExtra=@($newPayloadMap.Keys|Where-Object{!$basePayloadMap.ContainsKey($_)})
if($newPayloadMap.Count -ne 516 -or $payloadChanged.Count -ne 1 -or $payloadExtra.Count -ne 0 -or $payloadChanged[0] -ne $bankRel){
  throw "Payload diff unexpected: files=$($newPayloadMap.Count) changed=$($payloadChanged.Count) extra=$($payloadExtra.Count)"
}
$bankHash=Get-Sha $newBankPath

# Package the verified project. The only payload change from V6.6 is master_bank.bank.
$packLog=Join-Path $target 'pack.log'
$hadVorbis=Test-Path Env:ACECONV_BANK_VORBIS;$oldVorbis=$env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS='0.8'
try{& $ace pack $payloadNew $preview *> $packLog;$packCode=$LASTEXITCODE}
finally{if($hadVorbis){$env:ACECONV_BANK_VORBIS=$oldVorbis}else{Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue}}
if($packCode -ne 0){Get-Content $packLog -Tail 60;throw "aceconv pack failed: exit $packCode"}
$pkg=Get-Item -LiteralPath $preview;if($pkg.Length -le 0){throw 'Preview package empty'}
$packageHash=Get-Sha $preview

# Compare check-car diagnostics against the archived V6.6 baseline package.
$baseCheck=Join-Path $target 'check-car_v6_6_baseline.txt'
$newCheck=Join-Path $target 'check-car_v7_1.txt'
& $ace check-car $basePackage *> $baseCheck;$baseCheckCode=$LASTEXITCODE
& $ace check-car $preview *> $newCheck;$newCheckCode=$LASTEXITCODE
$baseDiag=@(Get-Content $baseCheck|Where-Object{$_ -match '^\s*(ERROR|warn)\b'}|ForEach-Object{$_.Trim()}|Sort-Object)
$newDiag=@(Get-Content $newCheck|Where-Object{$_ -match '^\s*(ERROR|warn)\b'}|ForEach-Object{$_.Trim()}|Sort-Object)
$baseErrors=@($baseDiag|Where-Object{$_ -match '^ERROR\b'}).Count
$baseWarnings=@($baseDiag|Where-Object{$_ -match '^warn\b'}).Count
$newErrors=@($newDiag|Where-Object{$_ -match '^ERROR\b'}).Count
$newWarnings=@($newDiag|Where-Object{$_ -match '^warn\b'}).Count
$diagnosticDiff=@(Compare-Object -ReferenceObject $baseDiag -DifferenceObject $newDiag)
$diffPath=Join-Path $target 'check-car_diff.txt'
if($diagnosticDiff.Count -eq 0){'No diagnostic differences between V6.6 baseline and V7.1.'|Set-Content -LiteralPath $diffPath -Encoding UTF8}
else{$diagnosticDiff|Format-Table -AutoSize|Out-String|Set-Content -LiteralPath $diffPath -Encoding UTF8}
if($baseErrors -ne 32 -or $baseWarnings -ne 5){throw "Unexpected V6.6 check-car baseline: $baseErrors errors / $baseWarnings warnings"}
if($newErrors -ne $baseErrors -or $newWarnings -ne $baseWarnings -or $diagnosticDiff.Count -ne 0){throw "V7.1 check-car regression: baseline $baseErrors/$baseWarnings, V7.1 $newErrors/$newWarnings, diff $($diagnosticDiff.Count)"}

# Unpack and verify every payload file SHA-256.
$unpackLog=Join-Path $target 'unpack.log'
& $ace unpack $preview $roundtrip *> $unpackLog;$unpackCode=$LASTEXITCODE
if($unpackCode -ne 0){Get-Content $unpackLog -Tail 60;throw "aceconv unpack failed: exit $unpackCode"}
$roundMap=Get-FileMap $roundtrip
$missing=@($newPayloadMap.Keys|Where-Object{!$roundMap.ContainsKey($_)})
$extra=@($roundMap.Keys|Where-Object{!$newPayloadMap.ContainsKey($_)})
$mismatches=@()
foreach($k in $newPayloadMap.Keys){if($roundMap.ContainsKey($k) -and $roundMap[$k] -ne $newPayloadMap[$k]){$mismatches+=,$k}}
if($roundMap.Count -ne 516 -or $missing.Count -ne 0 -or $extra.Count -ne 0 -or $mismatches.Count -ne 0){
  throw "Roundtrip failed: unpacked=$($roundMap.Count), missing=$($missing.Count), extra=$($extra.Count), SHA mismatches=$($mismatches.Count)"
}
$roundReport=[ordered]@{package=$preview;payload_files=$newPayloadMap.Count;unpacked_files=$roundMap.Count;missing=$missing;extra=$extra;sha256_mismatches=$mismatches;result='PASS'}
$roundPath=Join-Path $target 'roundtrip_report.json'
$roundReport|ConvertTo-Json -Depth 8|Set-Content -LiteralPath $roundPath -Encoding UTF8

# Final immutable-source verification after bank build/package/checks/roundtrip.
$sourceFinal=@()
foreach($before in $sourceBefore){
  $i=Get-Item -LiteralPath $before.Path;$h=Get-Sha $before.Path
  if($i.LastWriteTimeUtc.ToString('o') -ne $before.Utc -or $i.Length -ne $before.Bytes -or $h -ne $before.Sha256){throw "V6.6 timestamp/content changed during build: $($before.Path)"}
  $sourceFinal+=,[pscustomobject]@{path=$before.Path;last_write_time_utc=$before.Utc;bytes=$before.Bytes;sha256=$h;unchanged=$true}
}
$readmePath=Join-Path $target 'README.md'
$readmeLines=@(
  '# Ferrari SF-25 Sound Edition V7.1 Preview'
  ''
  ('Base version: V6.6' )
  ('Preview: '+$preview)
  ('Package bytes: '+$pkg.Length)
  ('Package SHA-256: '+$packageHash)
  'Not installed; runtime audition not performed.'
  ''
  'Transmission: drivetrain_speed range 0-390; all 311 curves shifted +30 X; 161 volume curves have -80 dB mute range 0-90 and linear 90-100 rejoin; MixerInput -0.5 dB.'
  ('Transmission gate: PASS; max error dB: '+$txGateMaxError)
  'engine_int: EventMixerMaster.volume relative offset -5 dB through 4200 RPM, linear taper to 0 dB at 4700 RPM.'
  ('engine_int gate: PASS; samples: '+$intGate.Count+'; max per-100-RPM step dB: '+$maxStep)
  ('check-car: V6.6 baseline '+$baseErrors+'/'+$baseWarnings+'; V7.1 '+$newErrors+'/'+$newWarnings+'; diagnostic differences: '+$diagnosticDiff.Count)
  ('roundtrip: '+$roundMap.Count+' files; missing '+$missing.Count+'; extra '+$extra.Count+'; SHA-256 mismatches '+$mismatches.Count)
  'Detailed tables: transmission_gate_table.csv and engine_int_gate_every100.csv.'
  'Logs: check-car_v6_6_baseline.txt, check-car_v7_1.txt, check-car_diff.txt, roundtrip_report.json, SHA256SUMS.txt.'
)
$readmeLines | Set-Content -LiteralPath $readmePath -Encoding UTF8
$manifest=[ordered]@{
  version='V7.1';built_at_utc=[DateTime]::UtcNow.ToString('o');base_version='V6.6'
  source_project=$source;build_tool=$ace;vorbis_setting='ACECONV_BANK_VORBIS=0.8'
  package=[ordered]@{path=$preview;bytes=$pkg.Length;sha256=$packageHash}
  transmission=[ordered]@{curves=$allSpeedIds.Count;volume_curves=$volIds.Count;pitch_curves=$propertyCounts['pitch'];original_points_shifted=$shiftedPoints;volume_points_muted=$mutedPoints;anchors_added=$addedAnchors;range='0-390';mixer_input_db=-0.5;tested_speeds=$gateSpeeds;max_error_db=$txGateMaxError;failures=$txGateFailures;result='PASS'}
  engine_int=[ordered]@{target='EventMixerMaster.volume';curve=$intMasterCurveGuid;rpm_samples=$intGate.Count;flat_db=-5;flat_through_rpm=4200;taper='4200-4700 linear';max_step_db=$maxStep;zero_points_before_4700=$zeroBeforeEnd.Count;failures=$intGateFailures;result='PASS'}
  payload=[ordered]@{file_count=$newPayloadMap.Count;changed_vs_v6_6=$payloadChanged;extra_vs_v6_6=$payloadExtra;changed_bank_sha256=$bankHash;strings_bank_sha256=$stringsHash;strings_bank_matches_v6_6=($stringsHash -eq $baseStringsHash);template_strings_bank_sha256=$templateStringsHash}
  check_car=[ordered]@{baseline_exit_code=$baseCheckCode;baseline_errors=$baseErrors;baseline_warnings=$baseWarnings;v7_1_exit_code=$newCheckCode;v7_1_errors=$newErrors;v7_1_warnings=$newWarnings;diagnostic_differences=$diagnosticDiff.Count;result='PASS'}
  roundtrip=[ordered]@{files=$roundMap.Count;missing=$missing.Count;extra=$extra.Count;sha256_mismatches=$mismatches.Count;result='PASS'}
  untouched_events=$untouchedHashes;v6_6_source_final=$sourceFinal
  installed=$false;runtime_auditioned=$false;timestamps_manually_modified=$false
}
$manifestPath=Join-Path $target 'build_manifest.json'
$manifest|ConvertTo-Json -Depth 16|Set-Content -LiteralPath $manifestPath -Encoding UTF8
$buildLog=Join-Path $target 'build_log.txt'
@(
  'V7.1 build completed.'
  ('Started/completed: '+(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz'))
  ('Source project: '+$source)
  ('Preview: '+$preview)
  ('Preview SHA-256: '+$packageHash)
  'ACECONV_BANK_VORBIS=0.8'
  ('Transmission gate: PASS; curves='+$allSpeedIds.Count+'; volume='+$volIds.Count+'; max error dB='+$txGateMaxError)
  ('engine_int gate: PASS; samples='+$intGate.Count+'; max 100-RPM step dB='+$maxStep)
  ('check-car: V6.6 '+$baseErrors+'/'+$baseWarnings+'; V7.1 '+$newErrors+'/'+$newWarnings+'; diff='+$diagnosticDiff.Count)
  ('roundtrip: files='+$roundMap.Count+'; missing='+$missing.Count+'; extra='+$extra.Count+'; hash mismatches='+$mismatches.Count)
  ('Payload changed: '+($payloadChanged -join ', '))
  'Installed: false'
  'Runtime auditioned: false'
  'V6.6 source/archive timestamps modified: false'
) | Set-Content -LiteralPath $buildLog -Encoding UTF8

# Hash the deliverables and verification records.
$hashTargets=@($preview,$newBankPath,$builtStrings.FullName,$changesPath,$manifestPath,$readmePath,$txGatePath,$intGatePath,$baseCheck,$newCheck,$diffPath,$roundPath,$fmodLog,$packLog,$unpackLog,$buildLog,$scriptPath)
$sumLines=@()
foreach($p in $hashTargets){$sumLines+=((Get-Sha $p)+'  '+$p)}
$sumPath=Join-Path $target 'SHA256SUMS.txt'
$sumLines|Set-Content -LiteralPath $sumPath -Encoding UTF8

# Archive the preview and its complete validation evidence.
New-Item -ItemType Directory -Path $archiveDir|Out-Null
$archiveItems=@($preview,$readmePath,$changesPath,$manifestPath,$txGatePath,$intGatePath,$baseCheck,$newCheck,$diffPath,$roundPath,$fmodLog,$packLog,$unpackLog,$buildLog,$sumPath,$scriptPath)
foreach($p in $archiveItems){Copy-Item -LiteralPath $p -Destination $archiveDir}
$archivedPackage=Join-Path $archiveDir ([IO.Path]::GetFileName($preview))
if((Get-Sha $archivedPackage) -ne $packageHash){throw 'Archived preview package hash mismatch'}
$archiveFiles=@(Get-ChildItem -LiteralPath $archiveDir -File)
$archPkg=Get-Item -LiteralPath $archivedPackage
$archiveInfo=[ordered]@{
  version='V7.1';archive_path=$archiveDir;file_count=($archiveFiles.Count+1)
  package_filename=$archPkg.Name;package_bytes=$archPkg.Length;package_sha256=(Get-Sha $archivedPackage)
  package_last_write_time_utc=$archPkg.LastWriteTimeUtc.ToString('o')
  package_timestamp_matches_work_preview=($archPkg.LastWriteTimeUtc -eq (Get-Item $preview).LastWriteTimeUtc)
  timestamps_manually_modified=$false
}
$archiveInfo|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $archiveDir 'archive_manifest.json') -Encoding UTF8

Write-Output '--- V7.1 VERIFIED RESULT ---'
Write-Output "PROJECT=$target"
Write-Output "PREVIEW=$preview"
Write-Output "PACKAGE_BYTES=$($pkg.Length)"
Write-Output "PACKAGE_SHA256=$packageHash"
Write-Output "TRANSMISSION_GATE=PASS CURVES=$($allSpeedIds.Count) VOLUME=$($volIds.Count) PITCH=$($propertyCounts['pitch']) POINTS_SHIFTED=$shiftedPoints MAX_ERROR_DB=$([Math]::Round($txGateMaxError,8))"
Write-Output "ENGINE_INT_GATE=PASS SAMPLES=$($intGate.Count) MAX_STEP_DB=$([Math]::Round($maxStep,8)) ZERO_BEFORE_4700=$($zeroBeforeEnd.Count)"
Write-Output "CHECK_CAR_BASELINE=$baseErrors/$baseWarnings V7_1=$newErrors/$newWarnings DIFF=$($diagnosticDiff.Count)"
Write-Output "ROUNDTRIP_FILES=$($roundMap.Count) MISSING=$($missing.Count) EXTRA=$($extra.Count) HASH_MISMATCH=$($mismatches.Count)"
Write-Output "ARCHIVE=$archiveDir FILES=$($archiveInfo.file_count)"
Write-Output 'INSTALLED=FALSE RUNTIME_AUDITIONED=FALSE'
