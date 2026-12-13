$ErrorActionPreference='Stop'
$culture=[Globalization.CultureInfo]::InvariantCulture
$work=Join-Path (Get-Location) 'work'
$base=Join-Path $work 'sf25_audiofix_v7_7_project'
$basePreview=Join-Path $work 'SF25_Experience_audiofix_v7_7_preview.kspkg'
$v66=Join-Path $work 'sf25_audiofix_v6_6_project'
$target=Join-Path $work 'sf25_audiofix_v7_8_project'
$preview=Join-Path $work 'SF25_Experience_audiofix_v7_8_preview.kspkg'
$fmodOut=Join-Path $work 'sf25_audiofix_v7_8_fmodbank'
$roundtrip=Join-Path $work 'sf25_audiofix_v7_8_roundtrip'
$bankStage=Join-Path $work 'v7_8_bank_stage'
$bankOnly=Join-Path $work 'v7_8_bank_only.kspkg'
$decompile=Join-Path $work 'v7_8_bank_decompiled'
$archive='D:\SF-25 Experience\versions\V7.8'
$ace=Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$txFile='metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$presetFile='metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
$gearFile='metadata\Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$extFile='metadata\Event\{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml'
$intFile='metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
$backfireFile='metadata\Event\{6b65983c-fc2f-4bfa-ad3f-cec8e7125c0c}.xml'
$txParam='{16d083f2-76f7-4605-b2eb-52bdd8f44b31}'
$txMixer='{a274aa75-9c10-4674-9a36-767c27d86239}'
$leakCurve='{e3cc5229-fa80-4ed6-8274-eae8f1d118a2}'
$leakPointA='{27857baf-ec69-40de-ac0f-6b11053b265c}'
$leakPointB='{0601a83a-e4eb-4e94-877a-a21627b9a560}'
$backfireCondition='{d56e2075-3474-4833-9642-d3a222401c09}'
$gearPreset='{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}'
$baselinePackageHash='8FE095C49D0CD56B55547844C0D0D002AA4C88E1D07647CFD7F840739DC472DE'
function Require([bool]$c,[string]$m){if(-not $c){throw $m}}
function Sha([string]$p){(Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToUpperInvariant()}
function FileMap([string]$root){$m=@{};foreach($f in Get-ChildItem -LiteralPath $root -File -Recurse){$r=$f.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\');$m[$r]=Sha $f.FullName};return ,$m}
function Doc([string]$p){$d=New-Object System.Xml.XmlDocument;$d.PreserveWhitespace=$true;$d.Load((Resolve-Path -LiteralPath $p));return $d}
function SaveDoc([System.Xml.XmlDocument]$d,[string]$p){$s=New-Object System.Xml.XmlWriterSettings;$s.Encoding=New-Object System.Text.UTF8Encoding($false);$s.Indent=$false;$s.NewLineHandling=[System.Xml.NewLineHandling]::None;$w=[System.Xml.XmlWriter]::Create($p,$s);try{$d.Save($w)}finally{$w.Dispose()}}
function ObjMap([System.Xml.XmlDocument]$d){$m=@{};foreach($o in $d.SelectNodes('/objects/object')){$m[[string]$o.GetAttribute('id')]=$o};return ,$m}
function Val([System.Xml.XmlElement]$o,[string]$n){$x=$o.SelectSingleNode("property[@name='$n']/value");if($null -eq $x){throw "Missing property $n on $($o.GetAttribute('id'))"};return [string]$x.InnerText}
function SetVal([System.Xml.XmlElement]$o,[string]$n,[string]$v){$x=$o.SelectSingleNode("property[@name='$n']/value");if($null -eq $x){throw "Missing property $n on $($o.GetAttribute('id'))"};$x.InnerText=$v}
function RelIds([System.Xml.XmlElement]$o,[string]$n){$r=$o.SelectSingleNode("relationship[@name='$n']");if($null -eq $r){throw "Missing relationship $n on $($o.GetAttribute('id'))"};return @($r.SelectNodes('destination')|%{[string]$_.InnerText})}
function Rows([System.Xml.XmlElement]$c,[hashtable]$m){$a=@();foreach($id in (RelIds $c 'automationPoints')){$p=$m[$id];if($null -eq $p){throw "Missing automation point $id"};$a+=,[pscustomobject]@{Id=$id;X=[double]::Parse((Val $p 'position'),$culture);Y=[double]::Parse((Val $p 'value'),$culture)}};return @($a|Sort-Object X)}
function Eval([object[]]$r,[double]$x){$a=@($r);if($a.Count -lt 2){throw 'Curve needs >=2 points'};foreach($p in $a){if([Math]::Abs($p.X-$x)-lt 1e-7){return [double]$p.Y}};if($x -le $a[0].X){return [double]$a[0].Y};if($x -ge $a[-1].X){return [double]$a[-1].Y};for($i=0;$i -lt $a.Count-1;$i++){if($a[$i].X -lt $x -and $a[$i+1].X -gt $x){$t=($x-$a[$i].X)/($a[$i+1].X-$a[$i].X);return ($a[$i].Y+(($a[$i+1].Y-$a[$i].Y)*$t))}};throw "Interpolation failed at $x"}
function SetPointX([hashtable]$m,[string]$id,[double]$x){$p=$m[$id];if($null -eq $p){throw "Point missing $id"};SetVal $p 'position' $x.ToString('0.########',$culture)}
function Diagnostics([string]$p){return @(Get-Content -LiteralPath $p|?{$_ -match '^\s*(ERROR|warn)\b'}|%{$_.Trim()}|Sort-Object)}
Write-Output 'PREFLIGHT'
foreach($p in @($base,$basePreview,$v66,$ace)){Require (Test-Path -LiteralPath $p) "Missing input: $p"}
foreach($p in @($preview,$fmodOut,$roundtrip,$bankStage,$bankOnly,$decompile,$archive)){Require (-not(Test-Path -LiteralPath $p)) "Output exists; refusing overwrite: $p"}
Require (Test-Path -LiteralPath $target) 'The existing V7.8 target must be the prevalidated clean V7.7 clone.'
$baseHash=Sha $basePreview
Require ($baseHash -eq $baselinePackageHash) "V7.7 preview hash mismatch: $baseHash"
$basePayload=Join-Path $base '_package_payload'
$payload=Join-Path $target '_package_payload'
$basePayloadMap=FileMap $basePayload
Require ($basePayloadMap.Count -eq 516) "V7.7 payload file count=$($basePayloadMap.Count)"
$assetMap=FileMap (Join-Path $base 'assets')
$baseTx=Doc (Join-Path $v66 $txFile)
$baseObjects=ObjMap $baseTx
$baseCurves=@()
foreach($c in $baseTx.SelectNodes('/objects/object[@class="AutomationCurve"]')){$p=$c.SelectSingleNode("relationship[@name='parameter']/destination");if($null -ne $p -and $p.InnerText -eq $txParam){$baseCurves+=,$c}}
Require ($baseCurves.Count -eq 311) "V6.6 baseline curves=$($baseCurves.Count)"
Write-Output 'Using prevalidated identical V7.7 project clone as V7.8 working tree.'


Write-Output 'TRANSMISSION: shift the 311 V6.6 curve coordinate sets by +50.'
$txPath=Join-Path $target $txFile
$tx=Doc $txPath;$txObjects=ObjMap $tx
$targetCurves=@()
foreach($c in $tx.SelectNodes('/objects/object[@class="AutomationCurve"]')){$p=$c.SelectSingleNode("relationship[@name='parameter']/destination");if($null -ne $p -and $p.InnerText -eq $txParam){$targetCurves+=,$c}}
Require ($targetCurves.Count -eq 312) "V7.7 speed-linked curves=$($targetCurves.Count); expected 311 baseline + leak"
$removed=New-Object 'System.Collections.Generic.HashSet[string]'
$ownerByCurve=@{}
foreach($a in $tx.SelectNodes('/objects/object[@class="Automator"]')){foreach($cid in (RelIds $a 'automationCurves')){$ownerByCurve[$cid]=$a}}
$pointRefCount=@{}
foreach($o in $tx.SelectNodes('/objects/object')){foreach($destRef in $o.SelectNodes('relationship/destination')){$refId=[string]$destRef.InnerText;if($pointRefCount.ContainsKey($refId)){$pointRefCount[$refId]++}else{$pointRefCount[$refId]=1}}}
$gateRows=New-Object System.Collections.Generic.List[object]
foreach($bc in $baseCurves){
  $id=[string]$bc.GetAttribute('id');$tc=$txObjects[$id]
  Require ($null -ne $tc -and $tc.GetAttribute('class') -eq 'AutomationCurve') "Target curve missing: $id"
  $br=Rows $bc $baseObjects;$ids=RelIds $tc 'automationPoints'
  $baseIds=New-Object 'System.Collections.Generic.HashSet[string]'
  foreach($r in $br){[void]$baseIds.Add($r.Id)}
  $extra=@($ids|?{-not $baseIds.Contains($_)})
  Require ($extra.Count -eq 1) "Expected one copied V7.7 tail point for $id; found $($extra.Count)"
  foreach($x in $extra){[void]$removed.Add($x)}
  $rel=$tc.SelectSingleNode("relationship[@name='automationPoints']")
  foreach($dest in @($rel.SelectNodes('destination'))){if(-not $baseIds.Contains([string]$dest.InnerText)){[void]$rel.RemoveChild($dest)}}
  $owner=$ownerByCurve[$id]
  Require ($null -ne $owner) "Curve Automator missing: $id"
  $property=Val $owner 'nameOfPropertyBeingAutomated'
  foreach($r in $br){$tp=$txObjects[$r.Id];Require ($null -ne $tp) "Baseline point missing $($r.Id)";SetVal $tp 'position' ($r.X+50).ToString('0.########',$culture);SetVal $tp 'value' (Val $baseObjects[$r.Id] 'value')}
  $gateRows.Add([pscustomobject]@{curve_id=$id;property=$property;baseline_points=$br.Count;target_points=$br.Count;baseline_min_x=($br|Measure-Object X -Minimum).Minimum;baseline_max_x=($br|Measure-Object X -Maximum).Maximum;target_min_x=(($br|%{$_.X+50}|Measure-Object -Minimum).Minimum);target_max_x=(($br|%{$_.X+50}|Measure-Object -Maximum).Maximum);coordinate_shift=50;coordinate_identity='PENDING';max_gain_error_db='PENDING'})
}
Require ($removed.Count -eq 311) "Tail duplicate points removed=$($removed.Count), expected311"
foreach($pointId in $removed){
  Require ($pointRefCount[$pointId] -eq 1) "Tail point has extra references: $pointId"
  $point=$txObjects[$pointId];Require ($null -ne $point -and $point.GetAttribute('class') -eq 'AutomationPoint') "Tail point object absent: $pointId"
  [void]$point.ParentNode.RemoveChild($point)
}
$leak=$txObjects[$leakCurve];Require ($null -ne $leak) 'Leak fade curve missing'
$leakIds=RelIds $leak 'automationPoints'
Require ($leakIds.Count -eq 2 -and $leakIds -contains $leakPointA -and $leakIds -contains $leakPointB) 'Leak fade point IDs changed'
SetPointX $txObjects $leakPointA 50;SetPointX $txObjects $leakPointB 65
$mixer=$txObjects[$txMixer];Require ($null -ne $mixer -and $mixer.GetAttribute('class') -eq 'MixerInput') 'Transmission MixerInput missing'
SetVal $mixer 'volume' '-0.3'
SaveDoc $tx $txPath

Write-Output 'PRESET: drivetrain_speed 0..400, initial 150.'
$presetPath=Join-Path $target $presetFile
$preset=Doc $presetPath;$presetObjects=ObjMap $preset;$param=$presetObjects[$txParam]
Require ($null -ne $param -and $param.GetAttribute('class') -eq 'GameParameter') 'drivetrain_speed parameter missing'
SetVal $param 'minimum' '0';SetVal $param 'maximum' '400'
Require ((Val $param 'initialValue') -eq '150') 'Unexpected drivetrain_speed initial value'
SaveDoc $preset $presetPath

Write-Output 'BACKFIRE: shift the instrument rpms condition by +50.'
$backPath=Join-Path $target $backfireFile
$back=Doc $backPath;$backObjects=ObjMap $back;$condition=$backObjects[$backfireCondition]
Require ($null -ne $condition -and $condition.GetAttribute('class') -eq 'ParameterCondition') 'Backfire trigger condition missing'
Require ((Val $condition 'minimum') -eq '3500' -and (Val $condition 'maximum') -eq '25000') 'Backfire trigger baseline is not 3500..25000'
SetVal $condition 'minimum' '3550';SetVal $condition 'maximum' '25050'
SaveDoc $back $backPath

Write-Output 'SOURCE GATES: validate curve scope, leak fade, mixer, conditions and preserved events.'
$txDoc=Doc $txPath;$txObjects=ObjMap $txDoc
$curves78=@()
foreach($c in $txDoc.SelectNodes('/objects/object[@class="AutomationCurve"]')){$p=$c.SelectSingleNode("relationship[@name='parameter']/destination");if($null -ne $p -and $p.InnerText -eq $txParam){$curves78+=,$c}}
Require ($curves78.Count -eq 312) "V7.8 original speed curves=$($curves78.Count)"
$leakRows=Rows $txObjects[$leakCurve] $txObjects
Require ($leakRows.Count -eq 2 -and $leakRows[0].X -eq 50 -and $leakRows[0].Y -eq -80 -and $leakRows[1].X -eq 65 -and $leakRows[1].Y -eq 0) 'Leak fade must be 50:-80 to 65:0'
$low=@(0,1,25,49|%{Eval $leakRows $_})
Require (@($low|?{$_ -ne -80}).Count -eq 0) 'Leak automation not muted below speed50'
Require ((Val $txObjects[$txMixer] 'volume') -eq '-0.3') 'MixerInput is not -0.3 dB'
$gearPath=Join-Path $target $gearFile;$gear=Doc $gearPath;$gearObjects=ObjMap $gear
$gearHash=Sha $gearPath
Require ($gearHash -eq (Sha (Join-Path $base $gearFile))) 'Gearbox Event changed from V7.7'
$gearConditions=@($gear.SelectNodes('/objects/object[@class="ParameterCondition"]'))
Require ($gearConditions.Count -eq 2) 'Gearbox must have two conditions'
foreach($c in $gearConditions){Require ((Val $c 'minimum') -eq '0' -and (Val $c 'maximum') -eq '5') 'Gearbox condition is not 0..5';Require ((RelIds $c 'parameter') -contains $txParam) 'Gearbox condition parameter is not drivetrain_speed'}
$gearPresetLinked=$false
foreach($o in $gearObjects.Values){if($o.GetAttribute('class') -eq 'ParameterProxy' -and (RelIds $o 'preset') -contains $gearPreset){$gearPresetLinked=$true}}
Require $gearPresetLinked 'Gearbox proxy does not reference the updated drivetrain_speed preset'
$extHash=Sha (Join-Path $target $extFile);$intHash=Sha (Join-Path $target $intFile)
Require ($extHash -eq (Sha (Join-Path $base $extFile))) 'EXT Event changed from V7.7'
Require ($intHash -eq (Sha (Join-Path $base $intFile))) 'INT Event changed from V7.7'
Require ((Val $condition 'minimum') -eq '3550' -and (Val $condition 'maximum') -eq '25050') 'Backfire trigger shift not applied'

$meta77=FileMap (Join-Path $base 'metadata');$meta78=FileMap (Join-Path $target 'metadata')
$metaChanged=@()
foreach($k in $meta77.Keys){Require ($meta78.ContainsKey($k)) "Metadata missing: $k";if($meta77[$k] -ne $meta78[$k]){$metaChanged+=,$k}}
$metaExtra=@($meta78.Keys|?{-not $meta77.ContainsKey($_)})
$expected=@('Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml','ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml','Event\{6b65983c-fc2f-4bfa-ad3f-cec8e7125c0c}.xml')
Require ($metaExtra.Count -eq 0) 'Unexpected metadata files added'
Require ($metaChanged.Count -eq 3 -and @($metaChanged|?{$expected -notcontains $_}).Count -eq 0) "Unexpected metadata diffs: $($metaChanged -join ',')"
$assets78=FileMap (Join-Path $target 'assets')
Require ($assets78.Count -eq $assetMap.Count) 'Asset file count changed'
foreach($k in $assetMap.Keys){Require ($assets78.ContainsKey($k) -and $assets78[$k] -eq $assetMap[$k]) "Asset changed: $k"}

Write-Output 'STATIC GATE: 161 volume curves x 701 samples (0.5 step); verify coordinate identity for all 311.'
$gateById=@{};foreach($r in $gateRows){$gateById[$r.curve_id]=$r}
$maxGainError=0.0;$gainSamples=0;$coordFailures=0
foreach($bc in $baseCurves){
  $id=[string]$bc.GetAttribute('id');$bRows=Rows $bc $baseObjects;$tRows=Rows $txObjects[$id] $txObjects
  Require ($bRows.Count -eq $tRows.Count) "Point count mismatch: $id"
  $rowCoordFail=$false
  for($i=0;$i -lt $bRows.Count;$i++){if([Math]::Abs($bRows[$i].X+50-$tRows[$i].X) -gt 1e-6 -or [Math]::Abs($bRows[$i].Y-$tRows[$i].Y) -gt 1e-6){$coordFailures++;$rowCoordFail=$true}}
  $rowMax=0.0
  if($gateById[$id].property -eq 'volume'){
    for($j=0;$j -le 700;$j++){$s=50+($j*0.5);$err=[Math]::Abs((Eval $tRows $s)-(Eval $bRows ($s-50)));if($err -gt $rowMax){$rowMax=$err};if($err -gt $maxGainError){$maxGainError=$err};$gainSamples++}
  }
  $gateById[$id].coordinate_identity=if($rowCoordFail){'FAIL'}else{'PASS'}
  $gateById[$id].max_gain_error_db=$rowMax.ToString('0.000000000',$culture)
}
Require ($coordFailures -eq 0) "Coordinate identity failures=$coordFailures"
Require ($gainSamples -eq 112861) "Unexpected gain sample count=$gainSamples"
Require ($maxGainError -le 0.000001) "Gain equivalence error=$maxGainError dB"
$gateRows|Sort-Object property,curve_id|Export-Csv (Join-Path $target 'transmission_v7_8_gate.csv') -NoTypeInformation -Encoding UTF8


$gateTable=@(
'# V7.8 靜態 Gate 表','',
'| Gate | 規則 | 實測結果 | 判定 |',
'|---|---|---:|---|',
'| Transmission 曲線 | 161 volume + 150 pitch | 311 條，V6.6 基準 311 條 | PASS |',
'| 座標轉換 | 所有 V6.6 控制點 X +50、Y 不變 | 逐點相同；移除 V7.7 複製尾點 311 個 | PASS |',
("| 音量函數 | V7.8 gain(s) = V6.6 gain(s-50)，s=50..400 | $gainSamples 次取樣；最大絕對誤差 $($maxGainError.ToString('0.000000000',$culture)) dB | PASS |"),
'| 低速靜音 | s <50 時 leak automation = -80 dB | 0、1、25、49 全部 -80 dB | PASS |',
'| Leak automation | 起點 50、fade endpoint 65 | 50:-80 dB；65:0 dB | PASS |',
'| MixerInput | -0.3 dB | -0.3 dB | PASS |',
'| drivetrain_speed | Preset 0..400、initial 150 | 0..400 / 150 | PASS |',
'| Gearbox conditions | drivetrain_speed 0..5 | 兩條條件皆 0..5，與新 Preset 有效域相交 | PASS |',
'| Gearbox 保留 | Spatialiser、Shuffle、+3 dB | Event SHA-256 與 V7.7 完全相同 | PASS |',
'| Backfire trigger | 原 3500..25000 整體 +50 | 3550..25050；rpms preset 維持 0..25000 | PASS* |',
'| engine_ext | 保留 V7.7 EXT fixes | Event SHA-256 與 V7.7 完全相同 | PASS |',
'| engine_int | 不變 | Event SHA-256 與 V7.7 完全相同 | PASS |',
'| 來源音訊資產 | 保留 | V6.6 assets SHA-256 全部相同 | PASS |',
'',
'* Backfire rpms preset 上限仍為 25000；因此 condition 上界 25050 超過參數上限，實際可達值仍受參數有效域限制。'
)
$gateTable|Set-Content (Join-Path $target 'V7.8_gate_table_zh-TW.md') -Encoding UTF8

Write-Output 'FMOD BUILD: aceconv fmodbank, Vorbis quality 0.8.'
New-Item -ItemType Directory -Path $fmodOut|Out-Null
$hadVorbis=Test-Path Env:ACECONV_BANK_VORBIS;$oldVorbis=$env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS='0.8'
try{& $ace fmodbank $target $fmodOut *> (Join-Path $target 'fmodbank_build.log');$fmodCode=$LASTEXITCODE}
finally{if($hadVorbis){$env:ACECONV_BANK_VORBIS=$oldVorbis}else{Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue}}
Require ($fmodCode -eq 0) "aceconv fmodbank failed: $fmodCode"
$builtBank=Get-ChildItem -LiteralPath $fmodOut -File -Recurse|? Name -eq 'master_bank_template.bank'|Select-Object -First 1
Require ($null -ne $builtBank -and $builtBank.Length -gt 0) 'master_bank_template.bank missing'
$payloadBank=Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
$stringsPath=Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
Require (Test-Path $payloadBank) 'V7.7 payload bank missing'
Copy-Item -LiteralPath $builtBank.FullName -Destination (Join-Path $target '_bank\master_bank_template.bank') -Force
Copy-Item -LiteralPath $builtBank.FullName -Destination $payloadBank -Force
$payloadMap=FileMap $payload
Require ($payloadMap.Count -eq 516) "Payload files=$($payloadMap.Count)"
$payloadDiff=@()
foreach($k in $basePayloadMap.Keys){Require ($payloadMap.ContainsKey($k)) "Payload file missing: $k";if($payloadMap[$k] -ne $basePayloadMap[$k]){$payloadDiff+=,$k}}
Require (@($payloadMap.Keys|?{-not $basePayloadMap.ContainsKey($_)}).Count -eq 0) 'Unexpected added payload files'
Require ($payloadDiff.Count -eq 1 -and $payloadDiff[0] -eq 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank') "Unexpected payload diff: $($payloadDiff -join ',')"
Require ((Sha $stringsPath) -eq $basePayloadMap['content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank']) 'Strings bank changed'
$payloadHashes=@()
foreach($f in Get-ChildItem -LiteralPath $payload -File -Recurse|Sort-Object FullName){$r=$f.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\');$payloadHashes+=,[pscustomobject]@{file=$r;bytes=$f.Length;sha256=(Sha $f.FullName)}}
$payloadHashes|Export-Csv (Join-Path $target 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8

Write-Output 'PACKAGE: aceconv pack with Vorbis quality 0.8.'
$hadVorbis=Test-Path Env:ACECONV_BANK_VORBIS;$oldVorbis=$env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS='0.8'
try{& $ace pack $payload $preview *> (Join-Path $target 'pack.log');$packCode=$LASTEXITCODE}
finally{if($hadVorbis){$env:ACECONV_BANK_VORBIS=$oldVorbis}else{Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue}}
Require ($packCode -eq 0) "aceconv pack failed: $packCode"
Require ((Test-Path $preview) -and (Get-Item $preview).Length -gt 0) 'V7.8 Preview missing or empty'
$packageHash=Sha $preview

Write-Output 'CHECK-CAR: V7.8 vs V7.7 baseline.'
$baseCheck=Join-Path $target 'check-car_baseline_v7_7.txt';$newCheck=Join-Path $target 'check-car_v7_8.txt'
& $ace check-car $basePreview *> $baseCheck;$baseCheckCode=$LASTEXITCODE
& $ace check-car $preview *> $newCheck;$newCheckCode=$LASTEXITCODE
$baseDiag=Diagnostics $baseCheck;$newDiag=Diagnostics $newCheck
$baseErrors=@($baseDiag|?{$_ -match '^ERROR\b'}).Count;$baseWarnings=@($baseDiag|?{$_ -match '^warn\b'}).Count
$newErrors=@($newDiag|?{$_ -match '^ERROR\b'}).Count;$newWarnings=@($newDiag|?{$_ -match '^warn\b'}).Count
$diagDiff=@(Compare-Object $baseDiag $newDiag -CaseSensitive)
if($diagDiff.Count -eq 0){'No diagnostic differences from V7.7.'|Set-Content (Join-Path $target 'check-car_diff.txt') -Encoding UTF8}else{$diagDiff|Format-Table|Out-String|Set-Content (Join-Path $target 'check-car_diff.txt') -Encoding UTF8}
Require ($baseErrors -eq 32 -and $baseWarnings -eq 5) "V7.7 check-car baseline=$baseErrors/$baseWarnings"
Require ($newErrors -eq $baseErrors -and $newWarnings -eq $baseWarnings -and $diagDiff.Count -eq 0 -and $baseCheckCode -eq $newCheckCode) "check-car delta failed; new=$newErrors/$newWarnings diff=$($diagDiff.Count)"

Write-Output 'ROUNDTRIP: unpack preview and compare the 516 payload file hashes.'
& $ace unpack $preview $roundtrip *> (Join-Path $target 'unpack.log');$unpackCode=$LASTEXITCODE
Require ($unpackCode -eq 0) "aceconv unpack failed: $unpackCode"
$roundMap=FileMap $roundtrip
$missing=@($payloadMap.Keys|?{-not $roundMap.ContainsKey($_)})
$extra=@($roundMap.Keys|?{-not $payloadMap.ContainsKey($_)})
$mismatch=@()
foreach($k in $payloadMap.Keys){if($roundMap.ContainsKey($k) -and $roundMap[$k] -ne $payloadMap[$k]){$mismatch+=,$k}}
Require ($roundMap.Count -eq 516 -and $missing.Count -eq 0 -and $extra.Count -eq 0 -and $mismatch.Count -eq 0) "Roundtrip failed files=$($roundMap.Count) missing=$($missing.Count) extra=$($extra.Count) mismatch=$($mismatch.Count)"
[ordered]@{result='PASS';package=$preview;package_sha256=$packageHash;files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;aceconv_vorbis='0.8'}|ConvertTo-Json -Depth 8|Set-Content (Join-Path $target 'roundtrip_report.json') -Encoding UTF8


Write-Output 'INDEPENDENT BANK CHECK: pack compiled bank, then fmod-decompile.'
New-Item -ItemType Directory -Path (Join-Path $bankStage 'content\sfx') -Force|Out-Null
Copy-Item -LiteralPath $payloadBank -Destination (Join-Path $bankStage 'content\sfx\master_bank.bank')
Copy-Item -LiteralPath $stringsPath -Destination (Join-Path $bankStage 'content\sfx\master_bank.strings.bank')
& $ace pack $bankStage $bankOnly *> (Join-Path $target 'bank_only_pack.log');$bankPackCode=$LASTEXITCODE
Require ($bankPackCode -eq 0) "Bank-only pack failed: $bankPackCode"
& $ace fmod-decompile $bankOnly 'master_bank' $decompile *> (Join-Path $target 'bank_decompile.log');$decompileCode=$LASTEXITCODE
Require ($decompileCode -eq 0) "Bank decompile failed: $decompileCode"
$compiledTxPath=Join-Path $decompile $txFile
$compiledPresetPath=Join-Path $decompile $presetFile
$compiledGearPath=Join-Path $decompile $gearFile
$compiledBackPath=Join-Path $decompile $backfireFile
foreach($p in @($compiledTxPath,$compiledPresetPath,$compiledGearPath,$compiledBackPath)){Require (Test-Path $p) "Compiled metadata missing: $p"}
$compiledTx=Doc $compiledTxPath;$compiledObjects=ObjMap $compiledTx
$compiledCurves=@()
foreach($c in $compiledTx.SelectNodes('/objects/object[@class="AutomationCurve"]')){$p=$c.SelectSingleNode("relationship[@name='parameter']/destination");if($null -ne $p -and $p.InnerText -eq $txParam){$compiledCurves+=,$c}}
Require ($compiledCurves.Count -eq 312) "Compiled drivetrain_speed curves=$($compiledCurves.Count)"
foreach($bc in $baseCurves){
  $id=[string]$bc.GetAttribute('id');$cc=$compiledObjects[$id]
  Require ($null -ne $cc) "Compiled curve absent: $id"
  $br=Rows $bc $baseObjects;$cr=Rows $cc $compiledObjects
  Require ($br.Count -eq $cr.Count) "Compiled point count mismatch: $id"
  for($i=0;$i -lt $br.Count;$i++){Require ([Math]::Abs($br[$i].X+50-$cr[$i].X) -le 0.0001 -and [Math]::Abs($br[$i].Y-$cr[$i].Y) -le 0.0001) "Compiled curve point mismatch: $id [$i]"}
}
$compiledLeak=Rows $compiledObjects[$leakCurve] $compiledObjects
Require ($compiledLeak.Count -eq 2 -and [Math]::Abs($compiledLeak[0].X-50) -lt .001 -and [Math]::Abs($compiledLeak[0].Y+80) -lt .001 -and [Math]::Abs($compiledLeak[1].X-65) -lt .001 -and [Math]::Abs($compiledLeak[1].Y) -lt .001) 'Compiled leak fade mismatch'
Require ([Math]::Abs([double](Val $compiledObjects[$txMixer] 'volume')+0.3) -lt .0001) 'Compiled MixerInput mismatch'
$compiledPreset=Doc $compiledPresetPath;$compiledPresetObjects=ObjMap $compiledPreset;$compiledParam=$compiledPresetObjects[$txParam]
Require ((Val $compiledParam 'minimum') -eq '0' -and (Val $compiledParam 'maximum') -eq '400' -and (Val $compiledParam 'initialValue') -eq '150') 'Compiled parameter preset mismatch'
$compiledGear=Doc $compiledGearPath;$compiledGearConditions=@($compiledGear.SelectNodes('/objects/object[@class="ParameterCondition"]'))
Require ($compiledGearConditions.Count -eq 2) 'Compiled Gearbox condition count mismatch'
foreach($c in $compiledGearConditions){Require ((Val $c 'minimum') -eq '0' -and (Val $c 'maximum') -eq '5' -and ((RelIds $c 'parameter') -contains $txParam)) 'Compiled Gearbox condition invalid'}
$compiledBack=Doc $compiledBackPath;$compiledBackObjects=ObjMap $compiledBack;$compiledCond=$compiledBackObjects[$backfireCondition]
Require ((Val $compiledCond 'minimum') -eq '3550' -and (Val $compiledCond 'maximum') -eq '25050') 'Compiled Backfire condition mismatch'

Write-Output 'REPORTS: manifest, audit report and Traditional Chinese Gate table.'
$manifest=[ordered]@{
 version='V7.8';base_version='V7.7';curve_reference='V6.6';built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
 build_tool=$ace;aceconv_bank_vorbis='0.8';base_preview_sha256=$baseHash
 transmission=[ordered]@{preset_minimum=0;preset_maximum=400;initial_value=150;baseline_curves=311;volume_curves=161;pitch_curves=150;coordinate_transform='all V6.6 X +50, Y unchanged';removed_v7_7_tail_points=$removed.Count;mixer_input_db=-0.3;leak='50:-80 dB to 65:0 dB';gain_samples=$gainSamples;gain_max_error_db=$maxGainError;static_gate='PASS'}
 trigger_conditions=[ordered]@{backfire_old='3500..25000';backfire_new='3550..25050';rpms_preset='0..25000 unchanged';gearbox='drivetrain_speed 0..5';engine_int='unchanged'}
 gearbox=[ordered]@{source_event_sha256=$gearHash;compiled_event_decompiled='PASS';conditions='2 x drivetrain_speed 0..5';multisounds=2;sounds_each=4;parent_volume_db=3;spatialiser_shuffle_preserved=$true}
 preserved=[ordered]@{engine_ext_sha256=$extHash;engine_int_sha256=$intHash;source_assets_identical=$true;metadata_changed=$metaChanged}
 payload=[ordered]@{files=$payloadMap.Count;changed_vs_v7_7=$payloadDiff;bank_sha256=(Sha $payloadBank);strings_bank_sha256=(Sha $stringsPath);strings_bank_unchanged=$true}
 check_car=[ordered]@{baseline_exit=$baseCheckCode;preview_exit=$newCheckCode;baseline_errors=$baseErrors;baseline_warnings=$baseWarnings;preview_errors=$newErrors;preview_warnings=$newWarnings;diagnostic_differences=$diagDiff.Count;result='PASS'}
 roundtrip=[ordered]@{files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;result='PASS'}
 compiled_bank=[ordered]@{independent_decompile='PASS';transmission_curves=311;gearbox='PASS';backfire='PASS'}
 package=[ordered]@{path=$preview;bytes=(Get-Item $preview).Length;sha256=$packageHash}
 installed=$false;runtime_auditioned=$false
}
$manifest|ConvertTo-Json -Depth 24|Set-Content (Join-Path $target 'V7.8_manifest.json') -Encoding UTF8
$report=@(
'# Ferrari SF-25 Sound Edition V7.8 驗證報告','',
('日期：'+(Get-Date).ToString('yyyy-MM-dd')+'（Asia/Taipei）'),
'基底：V7.7 Preview / metadata；Transmission 311 條曲線依 V6.6 控制點平移。',
'建置：ACECM aceconv，ACECONV_BANK_VORBIS=0.8。',
'狀態：Preview 已封裝，check-car 與 roundtrip 通過；未安裝，未進行遊戲內聽感測試。','',
'## Transmission','',
'- drivetrain_speed Preset：0..400，initial 150。',
'- 161 條 volume 與 150 條 pitch 曲線，所有 V6.6 控制點 X +50、Y 不變；已移除 V7.7 複製的 311 個 X=400 尾點。',
("- 音量靜態等價："+$gainSamples+" 次取樣，V7.8 gain(s) = V6.6 gain(s-50)，s=50..400；最大誤差 "+$maxGainError.ToString('0.000000000',$culture)+" dB。"),
'- Leak automation：50:-80 dB、65:0 dB；低於 50 時為 -80 dB。',
'- Transmission MixerInput：-0.3 dB。','',
'## Trigger / Gearbox','',
'- Backfire instrument rpms condition：3500..25000 → 3550..25050；rpms ParameterPreset 仍為 0..25000。',
'- Gearbox 兩條 drivetrain_speed ParameterCondition 維持 0..5；新的 0..400 Preset 涵蓋該範圍。',
'- Gearbox Event 與 V7.7 SHA-256 相同，Spatialiser、Shuffle、四聲部結構與 +3 dB 保留。','',
'## 保留範圍','',
'- engine_ext 與 V7.7 完全相同，保留 EXT fixes。',
'- engine_int 與 V7.7 完全相同，INT 未變更。',
'- Metadata 僅三份檔案改變：Transmission Event、drivetrain_speed ParameterPreset、Backfire Event；來源 assets SHA-256 全部相同。','',
'## 封裝驗證','',
("- check-car：V7.7 "+$baseErrors+" errors / "+$baseWarnings+" warnings；V7.8 "+$newErrors+" errors / "+$newWarnings+" warnings；診斷差異 "+$diagDiff.Count+"。"),
("- check-car exit code：V7.7 "+$baseCheckCode+"；V7.8 "+$newCheckCode+"。"),
("- Roundtrip："+$roundMap.Count+" 個檔案；missing 0、extra 0、SHA-256 mismatch 0。"),
'- 編譯 Bank 獨立解包後，Transmission 311 曲線、Leak、MixerInput、Preset、Gearbox conditions 與 Backfire trigger 均通過。',
'- 未安裝，未執行遊戲內播放或聽感測試。'
)
$report|Set-Content (Join-Path $target 'V7.8_verified_report_zh-TW.md') -Encoding UTF8
@(
'Ferrari SF-25 Sound Edition V7.8 Preview',
('Base V7.7 Preview SHA-256: '+$baseHash),
('Preview: '+$preview),('Package SHA-256: '+$packageHash),
('Bank SHA-256: '+(Sha $payloadBank)),('Strings bank SHA-256: '+(Sha $stringsPath)),
'Transmission: drivetrain_speed 0..400; 311 baseline curves shifted +50; 311 V7.7 copied tail points removed.',
'Transmission leak: 50:-80 dB to 65:0 dB; MixerInput -0.3 dB.',
'Gearbox: conditions 0..5; Spatialiser and Shuffle retained; parent +3 dB.',
'Backfire trigger: rpms condition 3550..25050; rpms preset remains 0..25000.',
("check-car "+$baseErrors+"/"+$baseWarnings+" vs "+$newErrors+"/"+$newWarnings+"; diff "+$diagDiff.Count),
("Roundtrip "+$roundMap.Count+" files; missing 0; extra 0; SHA mismatch 0."),
'Installed: false','In-game audition: not performed'
)|Set-Content (Join-Path $target 'build_log.txt') -Encoding UTF8

Write-Output 'ARCHIVE: write V7.8 immutable version folder and verify SHA256SUMS.'
New-Item -ItemType Directory -Path $archive|Out-Null
$archiveNames=@((Split-Path -Leaf $preview),'master_bank.bank','master_bank.strings.bank','V7.8_manifest.json','V7.8_verified_report_zh-TW.md','V7.8_gate_table_zh-TW.md','build_log.txt','build_sf25_audiofix_v7_8.ps1','transmission_v7_8_gate.csv','payload_file_hashes.csv','check-car_baseline_v7_7.txt','check-car_v7_8.txt','check-car_diff.txt','roundtrip_report.json','fmodbank_build.log','pack.log','unpack.log','bank_only_pack.log','bank_decompile.log')
foreach($name in $archiveNames){
 $src=if($name -eq (Split-Path -Leaf $preview)){$preview}elseif($name -eq 'master_bank.bank'){$payloadBank}elseif($name -eq 'master_bank.strings.bank'){$stringsPath}elseif($name -eq 'build_sf25_audiofix_v7_8.ps1'){Join-Path $work $name}else{Join-Path $target $name}
 Require (Test-Path $src) "Archive input missing: $src";Copy-Item -LiteralPath $src -Destination $archive
}
$archiveRows=@()
foreach($f in Get-ChildItem -LiteralPath $archive -File|Sort-Object Name){$archiveRows+=,[pscustomobject]@{file=$f.Name;bytes=$f.Length;sha256=(Sha $f.FullName)}}
[ordered]@{version='V7.8';base_version='V7.7';archive_path=$archive;created_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK');base_preview_sha256=$baseHash;package_sha256=$packageHash;files=$archiveRows;installed=$false}|ConvertTo-Json -Depth 14|Set-Content (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$sumLines=@()
foreach($f in Get-ChildItem -LiteralPath $archive -File|? Name -ne 'SHA256SUMS.txt'|Sort-Object Name){$sumLines+=(Sha $f.FullName)+'  '+$f.Name}
$sumLines|Set-Content (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII
$bad=@()
foreach($line in Get-Content (Join-Path $archive 'SHA256SUMS.txt')){if($line -match '^([A-Fa-f0-9]{64})  (.+)$'){$h=$Matches[1].ToUpperInvariant();$n=$Matches[2];$p=Join-Path $archive $n;if(-not(Test-Path $p)-or(Sha $p)-ne $h){$bad+=,$n}}else{$bad+='invalid line'}}
Require ($bad.Count -eq 0) "Archive checksum failures: $($bad -join ',')"
$sourceMeta=FileMap (Join-Path $base 'metadata')
Require ($sourceMeta.Count -eq $meta77.Count) 'V7.7 source metadata count changed'
foreach($k in $meta77.Keys){Require ($sourceMeta[$k] -eq $meta77[$k]) "V7.7 source metadata modified: $k"}
Require ((Sha $basePreview) -eq $baseHash) 'V7.7 baseline preview changed'
Write-Output '--- V7.8 BUILD VERIFIED ---'
Write-Output "TRANSMISSION=PASS CURVES=311 VOLUME=161 PITCH=150 SHIFT=+50 TAIL_REMOVED=$($removed.Count) PRESET=0..400 MIXER=-0.3"
Write-Output "STATIC_GAIN_GATE=PASS SAMPLES=$gainSamples MAX_ERROR_DB=$($maxGainError.ToString('0.000000000',$culture)) LEAK_SILENT_BELOW=50"
Write-Output 'GEARBOX=PASS CONDITIONS=0..5 SPATIALISER=KEPT SHUFFLE=KEPT PARENT=+3dB'
Write-Output 'BACKFIRE=3550..25050 EXT=UNCHANGED INT=UNCHANGED'
Write-Output "CHECK_CAR=$baseErrors/$baseWarnings VS $newErrors/$newWarnings DIFF=$($diagDiff.Count)"
Write-Output "ROUNDTRIP=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"
Write-Output "COMPILED_BANK=PASS PAYLOAD_FILES=$($payloadMap.Count) PAYLOAD_DIFF=$($payloadDiff.Count)"
Write-Output "ARCHIVE=$archive FILES=$((Get-ChildItem $archive -File).Count) SHA256SUMS=$($sumLines.Count) VERIFIED=PASS"
Write-Output 'INSTALLED=FALSE'







