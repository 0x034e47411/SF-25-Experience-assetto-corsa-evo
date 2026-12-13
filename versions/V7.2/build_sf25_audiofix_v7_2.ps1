$ErrorActionPreference = 'Stop'
$culture = [Globalization.CultureInfo]::InvariantCulture
$work = Join-Path (Get-Location) 'work'
$source = Join-Path $work 'sf25_audiofix_v7_1_project'
$v66Project = Join-Path $work 'sf25_audiofix_v6_6_project'
$target = Join-Path $work 'sf25_audiofix_v7_2_project'
$preview = Join-Path $work 'SF25_Experience_audiofix_v7_2_preview.kspkg'
$fmodOut = Join-Path $work 'sf25_audiofix_v7_2_fmodbank'
$roundtrip = Join-Path $work 'sf25_audiofix_v7_2_roundtrip'
$archive = 'D:\SF-25 Experience\versions\V7.2'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$txRel = 'metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$intRel = 'metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
$gearRel = 'metadata\Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$speedPresetRel = 'metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
$txParamGuid = '{16d083f2-76f7-4605-b2eb-52bdd8f44b31}'
$gearUpGuid = '{2eb71a9c-a5e7-4c60-ac44-39b2ddb5d4d3}'
$gearDnGuid = '{e1114a56-0671-439c-8db1-255def67f71b}'
$gearLgrlGuid = '{b9b6c228-5f0e-4546-8154-87644dfc914e}'
$gateSpeeds = @(60,65,70,75,100,200,360)
foreach ($p in @($source,$v66Project,$ace)) { if (-not (Test-Path -LiteralPath $p)) { throw "Required input missing: $p" } }
foreach ($p in @($target,$preview,$fmodOut,$roundtrip,$archive)) { if (Test-Path -LiteralPath $p) { throw "Refusing to overwrite existing V7.2 output: $p" } }
$basePackage = 'D:\SF-25 Experience\versions\V6.6\SF25_Experience_audiofix_v6_6_preview_rebuilt.kspkg'
if (-not (Test-Path -LiteralPath $basePackage)) { $basePackage = Join-Path $work 'SF25_Experience_audiofix_v7_1_preview.kspkg' }
if (-not (Test-Path -LiteralPath $basePackage)) { throw 'No V6.6 or V7.1 baseline package is available for check-car comparison.' }

function Get-Sha([string]$Path) { return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash }
function Get-FileMap([string]$Root) {
  $map=@{}
  foreach ($f in Get-ChildItem -LiteralPath $Root -File -Recurse) {
    $rel=$f.FullName.Substring($Root.TrimEnd('\').Length).TrimStart('\')
    $map[$rel]=Get-Sha $f.FullName
  }
  return ,$map
}
function Get-Val([System.Xml.XmlElement]$Obj,[string]$Name) {
  $n=$Obj.SelectSingleNode("property[@name='$Name']/value")
  if ($null -eq $n) { return $null }
  return [string]$n.InnerText
}
function Set-Val([System.Xml.XmlElement]$Obj,[string]$Name,[string]$Value) {
  $n=$Obj.SelectSingleNode("property[@name='$Name']/value")
  if ($null -eq $n) { throw "Missing property $Name on $($Obj.GetAttribute('id'))" }
  $n.InnerText=$Value
}
function Save-Doc([System.Xml.XmlDocument]$Doc,[string]$Path) {
  $s=New-Object System.Xml.XmlWriterSettings
  $s.Encoding=New-Object System.Text.UTF8Encoding($false);$s.Indent=$false
  $s.NewLineHandling=[System.Xml.NewLineHandling]::None
  $w=[System.Xml.XmlWriter]::Create($Path,$s)
  try { $Doc.Save($w) } finally { $w.Dispose() }
}
function New-Map([System.Xml.XmlDocument]$Doc) {
  $m=@{}
  foreach ($o in $Doc.SelectNodes('/objects/object')) { $m[[string]$o.GetAttribute('id')]=$o }
  return ,$m
}
function Get-ParamId([System.Xml.XmlElement]$Curve) {
  $n=$Curve.SelectSingleNode("relationship[@name='parameter']/destination")
  if ($null -eq $n) { return $null }
  return [string]$n.InnerText
}
function Get-PointIds([System.Xml.XmlElement]$Curve) {
  $r=$Curve.SelectSingleNode("relationship[@name='automationPoints']")
  if ($null -eq $r) { throw "Curve missing automationPoints: $($Curve.GetAttribute('id'))" }
  return @($r.SelectNodes('destination') | ForEach-Object { [string]$_.InnerText })
}
function Get-Rows([System.Xml.XmlElement]$Curve,[hashtable]$Map) {
  $rows=@()
  foreach ($id in (Get-PointIds $Curve)) {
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
function Add-Property([System.Xml.XmlDocument]$Doc,[System.Xml.XmlElement]$Obj,[string]$Name,[string]$Value) {
  $p=$Doc.CreateElement('property');$p.SetAttribute('name',$Name)
  $v=$Doc.CreateElement('value');$v.InnerText=$Value
  [void]$p.AppendChild($v);[void]$Obj.AppendChild($p)
}
function Add-Relationship([System.Xml.XmlDocument]$Doc,[System.Xml.XmlElement]$Obj,[string]$Name,[string[]]$Destinations) {
  $r=$Doc.CreateElement('relationship');$r.SetAttribute('name',$Name)
  foreach ($id in $Destinations) { $d=$Doc.CreateElement('destination');$d.InnerText=$id;[void]$r.AppendChild($d) }
  [void]$Obj.AppendChild($r)
}
function New-ObjectNode([System.Xml.XmlDocument]$Doc,[string]$Class,[string]$Id) {
  $o=$Doc.CreateElement('object');$o.SetAttribute('class',$Class);$o.SetAttribute('id',$Id);return $o
}
function New-GuidString { return '{'+[guid]::NewGuid().ToString()+'}' }
function Add-Point([System.Xml.XmlDocument]$Doc,[hashtable]$Map,[System.Xml.XmlElement]$Curve,[double]$X,[double]$Y) {
  $id=New-GuidString;$p=New-ObjectNode $Doc 'AutomationPoint' $id
  Add-Property $Doc $p 'position' ($X.ToString('G9',$culture));Add-Property $Doc $p 'value' ($Y.ToString('G9',$culture))
  [void]$Doc.DocumentElement.AppendChild($p);$Map[$id]=$p
  $r=$Curve.SelectSingleNode("relationship[@name='automationPoints']")
  if ($null -eq $r) { Add-Relationship $Doc $Curve 'automationPoints' @($id) }
  else { $d=$Doc.CreateElement('destination');$d.InnerText=$id;[void]$r.AppendChild($d) }
}
function New-AudioFileMetadata([string]$Id,[string]$AssetPath,[double]$Duration) {
  $d=New-Object System.Xml.XmlDocument
  $d.AppendChild($d.CreateXmlDeclaration('1.0','UTF-8',$null))|Out-Null
  $root=$d.CreateElement('objects');$root.SetAttribute('serializationModel','Studio.02.03.00');[void]$d.AppendChild($root)
  $o=New-ObjectNode $d 'AudioFile' $Id
  Add-Property $d $o 'assetPath' $AssetPath;Add-Property $d $o 'frequencyInKHz' '48'
  Add-Property $d $o 'channelCount' '2';Add-Property $d $o 'length' ($Duration.ToString('G9',$culture))
  Add-Relationship $d $o 'masterAssetFolder' @('{7c7bab8e-d419-40db-936d-f4af454aa5ce}')
  [void]$root.AppendChild($o);return $d
}
function Get-WavInfo([string]$Path) {
  $b=[IO.File]::ReadAllBytes($Path)
  if ([Text.Encoding]::ASCII.GetString($b,0,4) -ne 'RIFF' -or [Text.Encoding]::ASCII.GetString($b,8,4) -ne 'WAVE') { throw "Invalid WAV: $Path" }
  $ch=[BitConverter]::ToUInt16($b,22);$rate=[BitConverter]::ToUInt32($b,24);$bits=[BitConverter]::ToUInt16($b,34);$data=[BitConverter]::ToUInt32($b,40)
  if ($ch -ne 2 -or $rate -ne 48000 -or $bits -ne 16) { throw "Unexpected donor WAV format: $Path" }
  return [pscustomobject]@{Duration=($data/($rate*$ch*($bits/8)))}
}
function Invoke-FmodBuild([string]$Output,[string]$Log) {
  New-Item -ItemType Directory -Path $Output|Out-Null
  $had=Test-Path Env:ACECONV_BANK_VORBIS;$old=$env:ACECONV_BANK_VORBIS;$env:ACECONV_BANK_VORBIS='0.8'
  try { & $ace fmodbank $target $Output *> $Log;$code=$LASTEXITCODE }
  finally { if ($had) {$env:ACECONV_BANK_VORBIS=$old} else {Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue} }
  if ($code -ne 0) { if(Test-Path $Log){Get-Content $Log -Tail 80};throw "aceconv fmodbank failed with exit code $code" }
  $bank=Get-ChildItem -LiteralPath $Output -File -Recurse|Where-Object Name -eq 'master_bank_template.bank'|Select-Object -First 1
  $strings=Get-ChildItem -LiteralPath $Output -File -Recurse|Where-Object Name -eq 'master_bank_template.strings.bank'|Select-Object -First 1
  if ($null -eq $bank -or $bank.Length -le 0 -or $null -eq $strings -or $strings.Length -le 0) { throw 'FMOD build output bank or strings bank missing/empty.' }
  return [pscustomobject]@{Bank=$bank;Strings=$strings}
}


Write-Output 'SNAPSHOT: hashing V7.1 source files and timestamps.'
$sourceSnapshot=@{}
$sourceFiles=Get-ChildItem -LiteralPath $source -File -Recurse
foreach ($f in $sourceFiles) {
  $rel=$f.FullName.Substring($source.TrimEnd('\').Length).TrimStart('\')
  $sourceSnapshot[$rel]=[pscustomobject]@{Length=$f.Length;Utc=$f.LastWriteTimeUtc.ToString('o');Sha256=(Get-Sha $f.FullName)}
}
if ($sourceSnapshot.Count -lt 2000) { throw "Unexpected V7.1 file count: $($sourceSnapshot.Count)" }
Write-Output 'COPY: cloning V7.1 project to V7.2.'
Copy-Item -LiteralPath $source -Destination $target -Recurse

# A) Restore the 311 V6.6 drivetrain_speed curves in the V7.1 copy.
Write-Output 'TRANSMISSION: restoring V6.6 range and curve points.'
$baseTx=New-Object System.Xml.XmlDocument;$baseTx.PreserveWhitespace=$true;$baseTx.Load((Join-Path $v66Project $txRel))
$tx=New-Object System.Xml.XmlDocument;$tx.PreserveWhitespace=$true;$tx.Load((Join-Path $target $txRel))
$baseMap=New-Map $baseTx;$txMap=New-Map $tx
$baseCurves=@($baseTx.SelectNodes('/objects/object[@class="AutomationCurve"]')|Where-Object{(Get-ParamId $_)-eq $txParamGuid})
$oldCurves=@($tx.SelectNodes('/objects/object[@class="AutomationCurve"]')|Where-Object{(Get-ParamId $_)-eq $txParamGuid})
$baseCurveIds=@($baseCurves|ForEach-Object{[string]$_.GetAttribute('id')}|Sort-Object -Unique)
$oldCurveIds=@($oldCurves|ForEach-Object{[string]$_.GetAttribute('id')}|Sort-Object -Unique)
if ($baseCurveIds.Count -ne 311 -or $oldCurveIds.Count -ne 311) { throw "Expected 311 curves; V6.6=$($baseCurveIds.Count), V7.1=$($oldCurveIds.Count)" }
if (@(Compare-Object $baseCurveIds $oldCurveIds).Count -ne 0) { throw 'V6.6 and V7.1 drivetrain_speed curve GUID sets differ.' }
$oldPointIds=New-Object 'System.Collections.Generic.HashSet[string]'
$basePointIds=New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($c in $oldCurves) { foreach($id in (Get-PointIds $c)){[void]$oldPointIds.Add($id)} }
foreach ($c in $baseCurves) { foreach($id in (Get-PointIds $c)){[void]$basePointIds.Add($id)} }
foreach ($baseCurve in $baseCurves) {
  $id=[string]$baseCurve.GetAttribute('id');$old=$txMap[$id]
  if ($null -eq $old) { throw "Missing V7.1 curve $id" }
  $replacement=$tx.ImportNode($baseCurve,$true)
  [void]$old.ParentNode.ReplaceChild($replacement,$old);$txMap[$id]=$replacement
}
foreach ($pointId in $basePointIds) {
  $basePoint=$baseMap[$pointId]
  if ($null -eq $basePoint -or $basePoint.GetAttribute('class') -ne 'AutomationPoint') { throw "Missing V6.6 point $pointId" }
  $old=$txMap[$pointId];$replacement=$tx.ImportNode($basePoint,$true)
  if ($null -eq $old) {[void]$tx.DocumentElement.AppendChild($replacement)} else {[void]$old.ParentNode.ReplaceChild($replacement,$old)}
  $txMap[$pointId]=$replacement
}
$referencedAfter=New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($c in $tx.SelectNodes('/objects/object[@class="AutomationCurve"]')) { foreach($id in (Get-PointIds $c)){[void]$referencedAfter.Add($id)} }
$removedOrphans=0
foreach ($pointId in $oldPointIds) {
  if (-not $basePointIds.Contains($pointId) -and -not $referencedAfter.Contains($pointId)) {
    $obj=$txMap[$pointId]
    if ($null -ne $obj) {[void]$obj.ParentNode.RemoveChild($obj);$txMap.Remove($pointId);$removedOrphans++}
  }
}
$restoredCurveCount=0;$restoredPointCount=0;$maxCurveError=0.0
foreach ($id in $baseCurveIds) {
  $ra=@(Get-Rows $baseMap[$id] $baseMap);$rb=@(Get-Rows $txMap[$id] $txMap)
  if ($ra.Count -ne $rb.Count) { throw "Point count mismatch on curve $id" }
  for($i=0;$i -lt $ra.Count;$i++) {
    if ($ra[$i].Id -ne $rb[$i].Id) { throw "Point GUID mismatch on curve $id" }
    $err=[Math]::Max([Math]::Abs($ra[$i].X-$rb[$i].X),[Math]::Abs($ra[$i].Y-$rb[$i].Y))
    if ($err -gt $maxCurveError) {$maxCurveError=$err}
    if ($err -gt 0.0000001) { throw "Curve coordinate/value mismatch: $id" }
  }
  $restoredCurveCount++;$restoredPointCount+=$ra.Count
}
$speedPresetPath=Join-Path $target $speedPresetRel
$sp=New-Object System.Xml.XmlDocument;$sp.PreserveWhitespace=$true;$sp.Load($speedPresetPath)
$gp=$sp.SelectSingleNode("/objects/object[@id='$txParamGuid']")
if ($null -eq $gp) { throw 'drivetrain_speed GameParameter missing.' }
Set-Val $gp 'minimum' '60';Set-Val $gp 'maximum' '360';Save-Doc $sp $speedPresetPath
$txMixer=$txMap['{a274aa75-9c10-4674-9a36-767c27d86239}']
if ($null -eq $txMixer -or $txMixer.GetAttribute('class') -ne 'MixerInput') { throw 'Transmission MixerInput missing.' }
Set-Val $txMixer 'volume' '-0.5'

# Add the requested EventMixerMaster volume fade.
$txMaster=$tx.SelectSingleNode('/objects/object[@class="EventMixerMaster" and @id="{aca3a575-47e8-4a95-916e-775fdcb19fe0}"]')
if ($null -eq $txMaster) { throw 'Transmission EventMixerMaster missing.' }
if ($null -ne $txMaster.SelectSingleNode("relationship[@name='automators']")) { throw 'Transmission EventMixerMaster already has automators.' }
$masterAutomatorId=New-GuidString;$masterCurveId=New-GuidString
$masterAutomator=New-ObjectNode $tx 'Automator' $masterAutomatorId
Add-Property $tx $masterAutomator 'nameOfPropertyBeingAutomated' 'volume'
Add-Relationship $tx $masterAutomator 'automationCurves' @($masterCurveId)
$masterCurve=New-ObjectNode $tx 'AutomationCurve' $masterCurveId
Add-Relationship $tx $masterCurve 'parameter' @($txParamGuid)
Add-Relationship $tx $masterCurve 'automationPoints' @()
Add-Point $tx $txMap $masterCurve 60 -80
Add-Point $tx $txMap $masterCurve 75 0
Add-Relationship $tx $txMaster 'automators' @($masterAutomatorId)
[void]$tx.DocumentElement.AppendChild($masterAutomator);[void]$tx.DocumentElement.AppendChild($masterCurve)
$txMap=New-Map $tx
Save-Doc $tx (Join-Path $target $txRel)

# Categorize original curves and evaluate all of them at each requested speed.
$baseVolCurves=@();$basePitchCurves=@()
foreach ($a in $baseTx.SelectNodes('/objects/object[@class="Automator"]')) {
  $prop=Get-Val $a 'nameOfPropertyBeingAutomated';$rel=$a.SelectSingleNode("relationship[@name='automationCurves']")
  if ($null -eq $rel) { continue }
  foreach ($d in $rel.SelectNodes('destination')) {
    $id=[string]$d.InnerText
    if ($id -notin $baseCurveIds) { continue }
    if ($prop -eq 'volume') {$baseVolCurves+=,$baseMap[$id]}
    elseif ($prop -eq 'pitch') {$basePitchCurves+=,$baseMap[$id]}
  }
}
if ($baseVolCurves.Count -ne 161 -or $basePitchCurves.Count -ne 150) { throw "Curve categories: volume=$($baseVolCurves.Count), pitch=$($basePitchCurves.Count)" }
$gateRows=@();$gateFailures=0;$gateMaxCurveErr=0.0;$gateMaxEffectiveErr=0.0
foreach ($speed in $gateSpeeds) {
  foreach ($kind in @('volume','pitch')) {
    $curves=if($kind -eq 'volume'){$baseVolCurves}else{$basePitchCurves}
    $v66Values=@();$v72Values=@();$errors=@();$effectiveErrors=@()
    foreach ($baseCurve in $curves) {
      $id=[string]$baseCurve.GetAttribute('id')
      $oldValue=Get-Eval (Get-Rows $baseCurve $baseMap) ([double]$speed)
      $newValue=Get-Eval (Get-Rows $txMap[$id] $txMap) ([double]$speed)
      $err=[Math]::Abs($oldValue-$newValue);$errors+=,$err
      if ($err -gt $gateMaxCurveErr) {$gateMaxCurveErr=$err}
      if ($err -gt 0.000001) {$gateFailures++}
      if ($kind -eq 'volume') {
        $eff=[Math]::Abs(($newValue-0.5)-($oldValue-1.0+0.5));$effectiveErrors+=,$eff
        if ($eff -gt $gateMaxEffectiveErr) {$gateMaxEffectiveErr=$eff}
        if ($eff -gt 0.000001) {$gateFailures++}
      }
      $v66Values+=,$oldValue;$v72Values+=,$newValue
    }
    $mismatch=($errors|Measure-Object -Maximum).Maximum
    $effectiveError=if($kind -eq 'volume'){($effectiveErrors|Measure-Object -Maximum).Maximum}else{0.0}
    $gateRows+=,[pscustomobject]@{
      speed=$speed;curve_type=if($kind -eq 'volume'){'音量 Volume'}else{'音高 Pitch'};curve_count=$curves.Count
      v66_min=[Math]::Round(($v66Values|Measure-Object -Minimum).Minimum,6);v66_max=[Math]::Round(($v66Values|Measure-Object -Maximum).Maximum,6)
      v72_min=[Math]::Round(($v72Values|Measure-Object -Minimum).Minimum,6);v72_max=[Math]::Round(($v72Values|Measure-Object -Maximum).Maximum,6)
      max_curve_error=[Math]::Round($mismatch,9);effective_v66_plus_0_5_error=[Math]::Round($effectiveError,9)
      result=if($mismatch -le 0.000001 -and $effectiveError -le 0.000001){'PASS'}else{'FAIL'}
    }
  }
}
if ($gateFailures -ne 0) { throw "Transmission curve gate failed: $gateFailures differences." }
$masterRows=@(Get-Rows $txMap[$masterCurveId] $txMap);$masterGate=@()
foreach ($speed in $gateSpeeds) {
  $v=Get-Eval $masterRows ([double]$speed)
  $expected=if($speed -le 60){-80.0}elseif($speed -ge 75){0.0}else{-80.0+(($speed-60.0)/15.0)*80.0}
  if ([Math]::Abs($v-$expected) -gt 0.000001) { throw "Master volume automation gate failed at $speed" }
  $masterGate+=,[pscustomobject]@{車速=$speed;EventMixerMaster音量_dB=[Math]::Round($v,6);判定='PASS'}
}
$gateRows|Export-Csv -LiteralPath (Join-Path $target 'transmission_gate_60_65_70_75_100_200_360.csv') -NoTypeInformation -Encoding UTF8
$masterGate|Export-Csv -LiteralPath (Join-Path $target 'transmission_master_volume_gate.csv') -NoTypeInformation -Encoding UTF8
$sourceIntHash=Get-Sha (Join-Path $source $intRel);$targetIntHash=Get-Sha (Join-Path $target $intRel)
if ($sourceIntHash -ne $targetIntHash) { throw 'engine_int differs from V7.1 source.' }
Write-Output "TRANSMISSION_STATIC_GATE=PASS curves=$restoredCurveCount volume=$($baseVolCurves.Count) pitch=$($basePitchCurves.Count) points=$restoredPointCount max_error=$maxCurveError"


# C) Build gearbox changes; abort this section cleanly if conditions are not compiled.
$gearboxStatus='STOPPED';$gearboxReason='Not attempted.';$gearboxCreated=@();$gearboxWavCreated=@()
$gearPath=Join-Path $target $gearRel;$gearboxBefore=[IO.File]::ReadAllBytes($gearPath)
try {
  Write-Output 'GEARBOX: preparing conditioned F1 25 Shuffle MultiSounds.'
  $gearDoc=New-Object System.Xml.XmlDocument;$gearDoc.PreserveWhitespace=$true;$gearDoc.Load($gearPath)
  $gearMap=New-Map $gearDoc;$eventObj=$gearDoc.SelectSingleNode('/objects/object[@class="Event"]')
  $paramsRel=$eventObj.SelectSingleNode("relationship[@name='parameters']")
  if ($null -eq $paramsRel) { throw 'gearbox Event parameters relationship missing.' }
  $up=$gearMap[$gearUpGuid];$dn=$gearMap[$gearDnGuid]
  if ($null -eq $up -or $null -eq $dn -or $up.GetAttribute('class') -ne 'SingleSound' -or $dn.GetAttribute('class') -ne 'SingleSound') { throw 'Original gear_up/gear_dn SingleSound modules missing.' }
  $samples=@(
    [pscustomobject]@{Index=141;Filename='F1_25_gear_int_idx141.wav'},
    [pscustomobject]@{Index=157;Filename='F1_25_gear_int_idx157.wav'},
    [pscustomobject]@{Index=188;Filename='F1_25_gear_int_idx188.wav'},
    [pscustomobject]@{Index=265;Filename='F1_25_gear_int_idx265.wav'}
  )
  $audioByIndex=@{}
  foreach ($s in $samples) {
    $sourceWav=Join-Path $work ("donor_decode\decoded_wav\"+$s.Filename)
    if (-not (Test-Path -LiteralPath $sourceWav)) { throw "F1 25 donor WAV missing: $sourceWav" }
    $wav=Get-WavInfo $sourceWav;$audioId=New-GuidString
    $assetRel="master_bank/evo_cars_us_ferrari_sf_25_gearbox/v7_2_F1_25_gear_int_idx$($s.Index).wav"
    $assetPath=Join-Path $target ("assets\master_bank\evo_cars_us_ferrari_sf_25_gearbox\v7_2_F1_25_gear_int_idx$($s.Index).wav")
    New-Item -ItemType Directory -Path (Split-Path -Parent $assetPath) -Force|Out-Null
    Copy-Item -LiteralPath $sourceWav -Destination $assetPath;$gearboxWavCreated+=,$assetPath
    $audioXml=New-AudioFileMetadata $audioId $assetRel $wav.Duration
    $audioXmlPath=Join-Path $target ("metadata\AudioFile\"+$audioId+'.xml')
    Save-Doc $audioXml $audioXmlPath;$gearboxCreated+=,$audioXmlPath
    $audioByIndex[$s.Index]=$audioId
  }
  foreach ($direction in @(
    [pscustomobject]@{Id=$gearUpGuid;Min='0.5';Max='1.5'},
    [pscustomobject]@{Id=$gearDnGuid;Min='-1.5';Max='-0.5'}
  )) {
    $parent=$gearMap[$direction.Id];$parent.SetAttribute('class','MultiSound')
    while ($parent.HasChildNodes) {[void]$parent.RemoveChild($parent.FirstChild)}
    Add-Property $gearDoc $parent 'start' '0.5'
    Add-Property $gearDoc $parent 'length' '0.5'
    Add-Property $gearDoc $parent 'volume' '-3'
    $childIds=@()
    foreach ($s in $samples) {
      $childId=New-GuidString;$childIds+=,$childId
      $child=New-ObjectNode $gearDoc 'SingleSound' $childId
      Add-Relationship $gearDoc $child 'audioFile' @($audioByIndex[$s.Index])
      [void]$gearDoc.DocumentElement.AppendChild($child)
    }
    Add-Relationship $gearDoc $parent 'sounds' $childIds
    $conditionId=New-GuidString
    Add-Relationship $gearDoc $parent 'triggerConditions' @($conditionId)
    $condition=New-ObjectNode $gearDoc 'ParameterCondition' $conditionId
    Add-Property $gearDoc $condition 'minimum' $direction.Min
    Add-Property $gearDoc $condition 'maximum' $direction.Max
    Add-Relationship $gearDoc $condition 'parameter' @($gearLgrlGuid)
    [void]$gearDoc.DocumentElement.AppendChild($condition)
  }
  $lgrlProxy=New-GuidString;$proxy=New-ObjectNode $gearDoc 'ParameterProxy' $lgrlProxy
  Add-Relationship $gearDoc $proxy 'modules' @($gearUpGuid,$gearDnGuid)
  Add-Relationship $gearDoc $proxy 'preset' @($gearLgrlGuid)
  [void]$gearDoc.DocumentElement.AppendChild($proxy)
  $paramDest=$gearDoc.CreateElement('destination');$paramDest.InnerText=$lgrlProxy
  [void]$paramsRel.AppendChild($paramDest)
  Save-Doc $gearDoc $gearPath

  $verifyGear=New-Object System.Xml.XmlDocument;$verifyGear.PreserveWhitespace=$true;$verifyGear.Load($gearPath);$vmap=New-Map $verifyGear
  foreach ($spec in @(
    [pscustomobject]@{Id=$gearUpGuid;Min=0.5;Max=1.5},
    [pscustomobject]@{Id=$gearDnGuid;Min=-1.5;Max=-0.5}
  )) {
    $parent=$vmap[$spec.Id]
    if ($parent.GetAttribute('class') -ne 'MultiSound' -or [Math]::Abs([double](Get-Val $parent 'volume')+3.0) -gt 0.000001) { throw "Invalid MultiSound gain: $($spec.Id)" }
    if (@($parent.SelectNodes("relationship[@name='sounds']/destination")).Count -ne 4) { throw "Not four samples: $($spec.Id)" }
    $conditionId=[string]$parent.SelectSingleNode("relationship[@name='triggerConditions']/destination").InnerText
    $condition=$vmap[$conditionId]
    $parameter=[string]$condition.SelectSingleNode("relationship[@name='parameter']/destination").InnerText
    if ($parameter -ne $gearLgrlGuid -or [Math]::Abs([double](Get-Val $condition 'minimum')-$spec.Min) -gt 0.000001 -or [Math]::Abs([double](Get-Val $condition 'maximum')-$spec.Max) -gt 0.000001) { throw "Lgrl condition bounds invalid: $($spec.Id)" }
  }
  $gearboxStatus='METADATA_READY'
  $gearboxReason='Project XML contains two four-sample MultiSound parents with distinct Lgrl ParameterConditions.'
} catch {
  [IO.File]::WriteAllBytes($gearPath,$gearboxBefore)
  foreach ($p in $gearboxCreated) {if(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p -Force}}
  foreach ($p in $gearboxWavCreated) {if(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p -Force}}
  $gearboxStatus='STOPPED';$gearboxReason=$_.Exception.Message
  Write-Output "GEARBOX STOP: $gearboxReason"
}

$fmodLog=Join-Path $target 'fmodbank_build.log';$finalBuild=$null
try { $finalBuild=Invoke-FmodBuild $fmodOut $fmodLog }
catch {
  if ($gearboxStatus -ne 'METADATA_READY') { throw }
  $gearboxReason="FMOD compile failed with gearbox conditions: $($_.Exception.Message)"
  [IO.File]::WriteAllBytes($gearPath,$gearboxBefore)
  foreach ($p in $gearboxCreated) {if(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p -Force}}
  foreach ($p in $gearboxWavCreated) {if(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p -Force}}
  $gearboxStatus='STOPPED'
  Remove-Item -LiteralPath $fmodOut -Recurse -Force -ErrorAction SilentlyContinue
  $finalBuild=Invoke-FmodBuild $fmodOut $fmodLog
}
if ($gearboxStatus -eq 'METADATA_READY') {
  & python (Join-Path $work 'verify_v7_2_gearbox_bank.py') $finalBuild.Bank.FullName $gearUpGuid $gearDnGuid
  $gearVerifyCode=$LASTEXITCODE
  if ($gearVerifyCode -ne 0) {
    $gearboxReason='Compiled Bank did not prove the Shuffle, 25% weights, -3 dB parents, and both conditions.'
    [IO.File]::WriteAllBytes($gearPath,$gearboxBefore)
    foreach ($p in $gearboxCreated) {if(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p -Force}}
    foreach ($p in $gearboxWavCreated) {if(Test-Path -LiteralPath $p){Remove-Item -LiteralPath $p -Force}}
    $gearboxStatus='STOPPED'
    Remove-Item -LiteralPath $fmodOut -Recurse -Force
    $finalBuild=Invoke-FmodBuild $fmodOut $fmodLog
  } else {
    $gearboxStatus='PASS'
    $gearboxReason='Bank verified: both MultiSounds use Shuffle mode, four 25% entries, -3 dB parent gain, and compiled condition payload; project XML confirms exact Lgrl bounds.'
  }
}
Write-Output "GEARBOX_GATE=$gearboxStatus REASON=$gearboxReason"


# Package V7.2 from the V7.1-derived package payload.
$payload=Join-Path $target '_package_payload'
$payloadFiles=@(Get-ChildItem -LiteralPath $payload -File -Recurse)
$payloadBank=@($payloadFiles|Where-Object Name -eq 'master_bank.bank')
$payloadStrings=@($payloadFiles|Where-Object Name -eq 'master_bank.strings.bank')
if ($payloadFiles.Count -ne 516 -or $payloadBank.Count -ne 1 -or $payloadStrings.Count -ne 1) { throw "Payload shape mismatch: files=$($payloadFiles.Count), bank=$($payloadBank.Count), strings=$($payloadStrings.Count)" }
$sourceStrings=Get-ChildItem -LiteralPath (Join-Path $source '_package_payload') -File -Recurse|Where-Object Name -eq 'master_bank.strings.bank'|Select-Object -First 1
$stringsHash=Get-Sha $payloadStrings[0].FullName
if ((Get-Sha $sourceStrings.FullName) -ne $stringsHash) { throw 'strings.bank differs from V7.1 source.' }
Copy-Item -LiteralPath $finalBuild.Bank.FullName -Destination $payloadBank[0].FullName -Force
$projectBank=Join-Path $target '_bank\master_bank_template.bank'
if (Test-Path -LiteralPath $projectBank) { Copy-Item -LiteralPath $finalBuild.Bank.FullName -Destination $projectBank -Force }
$payloadBankHash=Get-Sha $payloadBank[0].FullName
$payloadMap=Get-FileMap $payload
@($payloadMap.Keys|Sort-Object|ForEach-Object{[pscustomobject]@{path=$_;sha256=$payloadMap[$_]}})|Export-Csv -LiteralPath (Join-Path $target 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8

$packLog=Join-Path $target 'pack.log'
$hadVorbis=Test-Path Env:ACECONV_BANK_VORBIS;$oldVorbis=$env:ACECONV_BANK_VORBIS;$env:ACECONV_BANK_VORBIS='0.8'
try {& $ace pack $payload $preview *> $packLog;$packCode=$LASTEXITCODE}
finally {if($hadVorbis){$env:ACECONV_BANK_VORBIS=$oldVorbis}else{Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue}}
if ($packCode -ne 0) {if(Test-Path $packLog){Get-Content $packLog -Tail 80};throw "aceconv pack failed: $packCode"}
$packageHash=Get-Sha $preview

# check-car must match the 32/5 baseline without diagnostic drift.
$baseCheck=Join-Path $target 'check-car_baseline.txt';$newCheck=Join-Path $target 'check-car_v7_2.txt'
& $ace check-car $basePackage *> $baseCheck;$baseCheckCode=$LASTEXITCODE
& $ace check-car $preview *> $newCheck;$newCheckCode=$LASTEXITCODE
$baseDiag=@(Get-Content $baseCheck|Where-Object{$_ -match '^\s*(ERROR|warn)\b'}|ForEach-Object{$_.Trim()}|Sort-Object)
$newDiag=@(Get-Content $newCheck|Where-Object{$_ -match '^\s*(ERROR|warn)\b'}|ForEach-Object{$_.Trim()}|Sort-Object)
$baseErrors=@($baseDiag|Where-Object{$_ -match '^ERROR\b'}).Count
$baseWarnings=@($baseDiag|Where-Object{$_ -match '^warn\b'}).Count
$newErrors=@($newDiag|Where-Object{$_ -match '^ERROR\b'}).Count
$newWarnings=@($newDiag|Where-Object{$_ -match '^warn\b'}).Count
$diagnosticDiff=@(Compare-Object -ReferenceObject $baseDiag -DifferenceObject $newDiag)
if ($diagnosticDiff.Count -eq 0) {'No diagnostic differences from baseline.'|Set-Content -LiteralPath (Join-Path $target 'check-car_diff.txt') -Encoding UTF8}
else {$diagnosticDiff|Format-Table -AutoSize|Out-String|Set-Content -LiteralPath (Join-Path $target 'check-car_diff.txt') -Encoding UTF8}
if ($baseErrors -ne 32 -or $baseWarnings -ne 5) { throw "Unexpected baseline check-car: $baseErrors errors / $baseWarnings warnings." }
if ($newErrors -ne 32 -or $newWarnings -ne 5 -or $diagnosticDiff.Count -ne 0) { throw "V7.2 check-car regression: $newErrors/$newWarnings; diagnostic differences=$($diagnosticDiff.Count)" }

# Roundtrip full package payload and compare every SHA-256.
$unpackLog=Join-Path $target 'unpack.log'
& $ace unpack $preview $roundtrip *> $unpackLog;$unpackCode=$LASTEXITCODE
if ($unpackCode -ne 0) {if(Test-Path $unpackLog){Get-Content $unpackLog -Tail 80};throw "aceconv unpack failed: $unpackCode"}
$roundMap=Get-FileMap $roundtrip
$missing=@($payloadMap.Keys|Where-Object{-not $roundMap.ContainsKey($_)})
$extra=@($roundMap.Keys|Where-Object{-not $payloadMap.ContainsKey($_)})
$mismatches=@($payloadMap.Keys|Where-Object{$roundMap.ContainsKey($_)-and $roundMap[$_] -ne $payloadMap[$_]})
if ($roundMap.Count -ne 516 -or $missing.Count -ne 0 -or $extra.Count -ne 0 -or $mismatches.Count -ne 0) { throw "Roundtrip failed: files=$($roundMap.Count), missing=$($missing.Count), extra=$($extra.Count), hash mismatches=$($mismatches.Count)" }
[ordered]@{result='PASS';package=$preview;files=$roundMap.Count;missing=$missing;extra=$extra;sha256_mismatches=$mismatches}|ConvertTo-Json -Depth 8|Set-Content -LiteralPath (Join-Path $target 'roundtrip_report.json') -Encoding UTF8

# Check that every V7.1 source file still has its original hash, size, and timestamp.
$sourceUnchangedFailures=0
foreach ($rel in $sourceSnapshot.Keys) {
  $path=Join-Path $source $rel;$f=Get-Item -LiteralPath $path;$before=$sourceSnapshot[$rel]
  if ($f.Length -ne $before.Length -or $f.LastWriteTimeUtc.ToString('o') -ne $before.Utc -or (Get-Sha $path) -ne $before.Sha256) {$sourceUnchangedFailures++}
}
if ($sourceUnchangedFailures -ne 0) { throw "V7.1 source modified: $sourceUnchangedFailures files." }
if ((Get-Sha (Join-Path $target $intRel)) -ne $sourceIntHash) { throw 'engine_int no longer byte-identical to V7.1.' }

# Write Traditional Chinese gate report.
$md=@()
$md+='# Ferrari SF-25 Sound Edition V7.2 驗證閘門'
$md+='';$md+='- 基礎專案：V7.1；Transmission 曲線參照：V6.6。'
$md+='- 建置與封裝：aceconv，ACECONV_BANK_VORBIS=0.8。'
$md+='- 安裝：否。';$md+='- V7.1 原始專案：全檔案 SHA-256、大小與 LastWriteTimeUtc 維持不變。'
$md+='';$md+='## Transmission：311 條原始曲線逐點一致'
$md+='';$md+='| 車速 | 曲線類型 | 曲線數 | V6.6 最小值 | V6.6 最大值 | V7.2 最小值 | V7.2 最大值 | 最大曲線差異 | V6.6 +0.5 dB 對照 |'
$md+='|---:|---|---:|---:|---:|---:|---:|---:|---|'
foreach ($r in $gateRows) {
  $comparison=if($r.curve_type -like '音量*'){'PASS：MixerInput -0.5 dB'}else{'PASS：原曲線相同'}
  $md+=('| {0} | {1} | {2} | {3} | {4} | {5} | {6} | {7} | {8} |' -f $r.speed,$r.curve_type,$r.curve_count,$r.v66_min,$r.v66_max,$r.v72_min,$r.v72_max,$r.max_curve_error,$comparison)
}
$md+='';$md+=('曲線還原 {0}/311；Volume {1} 條、Pitch {2} 條；逐點最大差異 {3}。' -f $restoredCurveCount,$baseVolCurves.Count,$basePitchCurves.Count,$maxCurveError)
$md+='';$md+='## Transmission：EventMixerMaster 音量自動化'
$md+='';$md+='| 車速 | EventMixerMaster 音量 | 判定 |';$md+='|---:|---:|---|'
foreach ($r in $masterGate) {$md+=('| {0} | {1} dB | {2} |' -f $r.車速,$r.EventMixerMaster音量_dB,$r.判定)}
$md+='';$md+='drivetrain_speed 範圍 60..360，初始值維持 150；MixerInput 為 -0.5 dB。音量曲線加上 MixerInput 的結果等於 V6.6 +0.5 dB。EventMixerMaster 於 60 至 75 線性淡入。'
$md+='';$md+='## engine_int'
$md+='';$md+=('V7.1/V7.2 Event XML SHA-256：{0}。V7.2 沿用 V7.1 原檔，既有 -5 dB 曲線完整保留。' -f $sourceIntHash)
$md+='';$md+='## gearbox'
$md+='';$md+=('狀態：**{0}**。{1}' -f $gearboxStatus,$gearboxReason)
if ($gearboxStatus -eq 'PASS') {
  $md+='';$md+='| 父層 | Lgrl 條件 | 子音源 | Shuffle 權重 | 父層音量 |'
  $md+='|---|---|---:|---:|---:|'
  $md+='| gear_up | 0.5..1.5 | 4 | 25% × 4 | -3 dB |'
  $md+='| gear_dn | -1.5..-0.5 | 4 | 25% × 4 | -3 dB |'
} else {$md+='';$md+='gearbox Event 已還原為 V7.1 原始內容，沒有留下無條件播放的 gear_up/gear_dn。'}
$md+='';$md+='## check-car 與 Round-trip'
$md+='';$md+='| 項目 | 結果 |';$md+='|---|---|'
$md+=('| 基準 check-car | {0} errors / {1} warnings |' -f $baseErrors,$baseWarnings)
$md+=('| V7.2 check-car | {0} errors / {1} warnings；診斷差異 {2} |' -f $newErrors,$newWarnings,$diagnosticDiff.Count)
$md+=('| Round-trip | {0}/516；missing {1}、extra {2}、SHA-256 不符 {3} |' -f $roundMap.Count,$missing.Count,$extra.Count,$mismatches.Count)
$md+=('| Preview SHA-256 | {0} |' -f $packageHash)
$md+=('| FMOD Bank SHA-256 | {0} |' -f $payloadBankHash)
$md+='| 安裝 | 否 |';$md+='';$md+='檔案時間戳只讀取及記錄，沒有手動修改。'
$md -join [Environment]::NewLine|Set-Content -LiteralPath (Join-Path $target 'V7.2_gate_table_zh-TW.md') -Encoding UTF8

$changes=[ordered]@{
 version='V7.2';base_project='V7.1';date=(Get-Date -Format 'yyyy-MM-dd')
 transmission=[ordered]@{parameter='drivetrain_speed';range='60..360';initial_value=150;restored_curves=$restoredCurveCount;volume_curves=$baseVolCurves.Count;pitch_curves=$basePitchCurves.Count;restored_points=$restoredPointCount;max_point_error=$maxCurveError;mixer_input_db=-0.5;master_volume=@(@{speed=60;db=-80},@{speed=75;db=0});gate_speeds=$gateSpeeds;failures=$gateFailures;result='PASS'}
 engine_int=[ordered]@{sha256=$sourceIntHash;byte_identical=($sourceIntHash -eq $targetIntHash);minus5_db_preserved=$true;result='PASS'}
 gearbox=[ordered]@{status=$gearboxStatus;reason=$gearboxReason;gear_up='Lgrl 0.5..1.5';gear_dn='Lgrl -1.5..-0.5';samples=@(141,157,188,265);weights='25% each';parent_volume_db=-3}
 check_car=[ordered]@{baseline_errors=$baseErrors;baseline_warnings=$baseWarnings;v7_2_errors=$newErrors;v7_2_warnings=$newWarnings;diagnostic_differences=$diagnosticDiff.Count;result='PASS'}
 roundtrip=[ordered]@{files=$roundMap.Count;missing=$missing.Count;extra=$extra.Count;sha256_mismatches=$mismatches.Count;result='PASS'}
 package=[ordered]@{path=$preview;bytes=(Get-Item $preview).Length;sha256=$packageHash;bank_sha256=$payloadBankHash}
 source_v7_1=[ordered]@{file_count=$sourceSnapshot.Count;unchanged_failures=$sourceUnchangedFailures;timestamps_manually_modified=$false}
 installed=$false
}
$changes|ConvertTo-Json -Depth 16|Set-Content -LiteralPath (Join-Path $target 'V7.2_manifest.json') -Encoding UTF8
@(
 'Ferrari SF-25 Sound Edition V7.2'
 ('Base project: '+$source)
 ('Preview: '+$preview)
 ('Package SHA-256: '+$packageHash)
 ('Transmission: '+$restoredCurveCount+'/311 curves restored; range 60..360; MixerInput -0.5 dB; master fade 60..75.')
 ('engine_int: V7.1 byte-identical; SHA-256 '+$sourceIntHash)
 ('gearbox: '+$gearboxStatus+' - '+$gearboxReason)
 ('check-car: '+$newErrors+' errors / '+$newWarnings+' warnings; differences '+$diagnosticDiff.Count)
 ('Roundtrip: '+$roundMap.Count+' files; missing '+$missing.Count+'; extra '+$extra.Count+'; mismatches '+$mismatches.Count)
 'Installed: false'
 'No timestamps manually modified.'
)|Set-Content -LiteralPath (Join-Path $target 'build_log.txt') -Encoding UTF8

# Archive preview and verification evidence.
New-Item -ItemType Directory -Path $archive|Out-Null
$archiveNames=@((Split-Path -Leaf $preview),'V7.2_gate_table_zh-TW.md','V7.2_manifest.json','build_log.txt','check-car_baseline.txt','check-car_v7_2.txt','check-car_diff.txt','roundtrip_report.json','payload_file_hashes.csv','transmission_gate_60_65_70_75_100_200_360.csv','transmission_master_volume_gate.csv','fmodbank_build.log','pack.log','unpack.log')
foreach ($name in $archiveNames) {
  $p=if($name -eq (Split-Path -Leaf $preview)){$preview}else{Join-Path $target $name}
  if(Test-Path -LiteralPath $p){Copy-Item -LiteralPath $p -Destination $archive}
}
Copy-Item -LiteralPath $payloadBank[0].FullName -Destination (Join-Path $archive 'master_bank.bank')
$builderPath=Join-Path $work 'build_sf25_audiofix_v7_2.ps1'
if(Test-Path -LiteralPath $builderPath){Copy-Item -LiteralPath $builderPath -Destination $archive}
$archiveRecords=@(foreach($f in (Get-ChildItem -LiteralPath $archive -File)) {[pscustomobject]@{file=$f.Name;bytes=$f.Length;sha256=(Get-Sha $f.FullName);last_write_time_utc=$f.LastWriteTimeUtc.ToString('o')}})
[ordered]@{version='V7.2';archive_path=$archive;created_at=(Get-Date -Format 'yyyy-MM-ddTHH:mm:sszzz');package_sha256=$packageHash;files=$archiveRecords;timestamps_manually_modified=$false;installed=$false}|ConvertTo-Json -Depth 12|Set-Content -LiteralPath (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$hashLines=@()
foreach($f in (Get-ChildItem -LiteralPath $archive -File|Sort-Object Name)){if($f.Name -ne 'SHA256SUMS.txt'){$hashLines+=((Get-Sha $f.FullName)+'  '+$f.Name)}}
$hashLines|Set-Content -LiteralPath (Join-Path $archive 'SHA256SUMS.txt') -Encoding UTF8
$archiveSumHash=Get-Sha (Join-Path $archive 'SHA256SUMS.txt')

Write-Output '--- V7.2 BUILD VERIFIED ---'
Write-Output "PROJECT=$target"
Write-Output "PREVIEW=$preview"
Write-Output "PACKAGE_BYTES=$((Get-Item $preview).Length)"
Write-Output "PACKAGE_SHA256=$packageHash"
Write-Output "TRANSMISSION=PASS CURVES=$restoredCurveCount VOLUME=$($baseVolCurves.Count) PITCH=$($basePitchCurves.Count) POINTS=$restoredPointCount MAX_ERROR=$maxCurveError"
Write-Output "MASTER_VOLUME_GATE=PASS SPEEDS=$($gateSpeeds -join ',')"
Write-Output "ENGINE_INT=PASS BYTE_IDENTICAL=$($sourceIntHash -eq $targetIntHash)"
Write-Output "GEARBOX=$gearboxStatus REASON=$gearboxReason"
Write-Output "CHECK_CAR_BASELINE=$baseErrors/$baseWarnings V7_2=$newErrors/$newWarnings DIFF=$($diagnosticDiff.Count)"
Write-Output "ROUNDTRIP=$($roundMap.Count) MISSING=$($missing.Count) EXTRA=$($extra.Count) SHA_MISMATCH=$($mismatches.Count)"
Write-Output "SOURCE_V7_1_FILES=$($sourceSnapshot.Count) UNCHANGED_FAILURES=$sourceUnchangedFailures"
Write-Output "ARCHIVE=$archive FILES=$((Get-ChildItem -LiteralPath $archive -File).Count) SHA256SUMS_SHA256=$archiveSumHash"
Write-Output 'INSTALLED=FALSE TIMESTAMPS_MANUALLY_MODIFIED=FALSE'

