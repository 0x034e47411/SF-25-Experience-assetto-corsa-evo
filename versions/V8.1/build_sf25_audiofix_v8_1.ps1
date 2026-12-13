$ErrorActionPreference='Stop'
$w=Join-Path (Get-Location).Path 'work'
$src=Join-Path $w 'sf25_audiofix_v8_project'
$srcPkg=Join-Path $w 'SF25_Experience_audiofix_v8_preview.kspkg'
$dst=Join-Path $w 'sf25_audiofix_v8_1_project'
$preview=Join-Path $w 'SF25_Experience_audiofix_v8_1_preview.kspkg'
$fmod=Join-Path $w 'sf25_audiofix_v8_1_fmodbank'
$round=Join-Path $w 'sf25_audiofix_v8_1_roundtrip'
$stage=Join-Path $w 'v8_1_bank_stage'
$bankPkg=Join-Path $w 'v8_1_bank_only.kspkg'
$dec=Join-Path $w 'v8_1_bank_decompiled'
$archive='D:\SF-25 Experience\versions\V8.1'
$ace=Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$txRel='metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$gearRel='metadata\Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$intRel='metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
$presetRel='metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
$stockGear=Join-Path $w 'stock_gearbox_direct_decompile_v81\metadata\Event\{c26b253e-1b45-4158-b7f6-aca8eb4c0404}.xml'
$speed='{16d083f2-76f7-4605-b2eb-52bdd8f44b31}'
$gearPreset='{2f4303f7-fe27-404b-857e-2da712ec9b3d}'
$upPreset='{8279553c-98a6-4f12-be4a-256641decb31}'
$dnPreset='{a2d2f706-b642-4781-b1fb-e4d6bd0c30c4}'
$upProxy='{aac40c39-f519-4c1f-88cf-baaecea38d4e}';$dnProxy='{7b6f8632-d40b-415a-893f-af463544b110}'
$upMulti='{2eb71a9c-a5e7-4c60-ac44-39b2ddb5d4d3}';$dnMulti='{e1114a56-0671-439c-8db1-255def67f71b}'
$intIds=@('{006a17ae-b299-433e-bd88-78a022aa0fe8}','{0a327f7b-a67a-4806-90d6-8e898054c7af}','{96001ff7-cb8c-437b-a290-1ca452892232}','{a6e5fb3b-c14e-49c0-8473-41a1ad268898}','{4e9c05f5-8587-4a74-90e5-cfd9b3398fa4}','{4fa9f646-0da8-43b9-9d2d-2d7cc2b142fe}')
function Need([bool]$b,[string]$m){if(-not $b){throw $m}}
function GetSha([string]$p){(Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToUpperInvariant()}
function X([string]$p){$d=New-Object System.Xml.XmlDocument;$d.PreserveWhitespace=$true;$d.Load((Resolve-Path -LiteralPath $p));$d}
function SX($d,[string]$p){$s=New-Object System.Xml.XmlWriterSettings;$s.Encoding=New-Object System.Text.UTF8Encoding($false);$s.Indent=$false;$s.NewLineHandling=[System.Xml.NewLineHandling]::None;$z=[System.Xml.XmlWriter]::Create($p,$s);try{$d.Save($z)}finally{$z.Dispose()}}
function O($d){$m=@{};foreach($q in $d.SelectNodes('/objects/object')){$m[$q.GetAttribute('id')]=$q};$m}
function V($o,[string]$n){$q=$o.SelectSingleNode("property[@name='$n']/value");if($null -eq $q){throw "Missing $n on $($o.GetAttribute('id'))"};[string]$q.InnerText}
function SetXmlValue($o,[string]$n,[string]$v){$q=$o.SelectSingleNode("property[@name='$n']/value");if($null -eq $q){throw "Missing $n on $($o.GetAttribute('id'))"};$q.InnerText=$v}
function D($o,[string]$n){$r=$o.SelectSingleNode("relationship[@name='$n']");if($null -eq $r){return ,@()};$a=@();foreach($q in $r.SelectNodes('destination')){$a+=([string]$q.InnerText).Trim()};,$a}
function Rel($d,$o,[string]$name,[string[]]$ids){$r=$d.CreateElement('relationship');$r.SetAttribute('name',$name);foreach($id in $ids){$q=$d.CreateElement('destination');$q.InnerText=$id;[void]$r.AppendChild($q)};[void]$o.AppendChild($r);$r}
function Prop($d,$o,[string]$n,[string]$v){$p=$d.CreateElement('property');$p.SetAttribute('name',$n);$q=$d.CreateElement('value');$q.InnerText=$v;[void]$p.AppendChild($q);[void]$o.AppendChild($p)}
function CurveList($d,[string]$pointId){$a=@();$owners=@{};foreach($q in $d.SelectNodes('/objects/object[@class="Automator"]')){$p=$q.SelectSingleNode("property[@name='nameOfPropertyBeingAutomated']/value");if($p){foreach($id in (D $q 'automationCurves')){$owners[$id]=$p.InnerText}}};foreach($q in $d.SelectNodes('/objects/object[@class="AutomationCurve"]')){if((D $q 'parameter') -contains $pointId){$a+=,[pscustomobject]@{Id=$q.GetAttribute('id');Owner=$owners[$q.GetAttribute('id')];Points=(D $q 'automationPoints')}}};,$a}
Write-Output 'V8.1 PREFLIGHT'
foreach($p in @($src,$srcPkg,$stockGear,$ace)){Need (Test-Path $p) "Missing input $p"}
foreach($p in @($preview,$fmod,$round,$stage,$bankPkg,$dec,$archive)){Need (-not(Test-Path $p)) "Output exists; refusing overwrite: $p"}
$srcManifest=Get-Content (Join-Path $src 'V8_manifest.json') -Raw -Encoding UTF8|ConvertFrom-Json
$srcPkgHash=GetSha $srcPkg;$srcTxHash=GetSha (Join-Path $src $txRel);$srcGearHash=GetSha (Join-Path $src $gearRel);$srcIntHash=GetSha (Join-Path $src $intRel)
$srcPayload=Join-Path $src '_package_payload';$srcStrings=Join-Path $srcPayload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank';$srcBank=Join-Path $srcPayload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
Need ($srcManifest.package.sha256 -eq $srcPkgHash -and $srcManifest.roundtrip.result -eq 'PASS' -and $srcManifest.roundtrip.files -eq 516) 'V8 source manifest/preview/roundtrip mismatch.'
$srcStringsHash=GetSha $srcStrings
$dstTxHash=$srcTxHash
if(-not(Test-Path $dst)){
 New-Item -ItemType Directory -Path $dst|Out-Null
 foreach($n in @('assets','metadata','_bank','_package_payload')){Copy-Item (Join-Path $src $n) -Destination $dst -Recurse}
 Copy-Item (Join-Path $src 'master_bank.fspro') -Destination $dst
}else{
 Need ((Get-ChildItem (Join-Path $dst '_package_payload') -Recurse -File).Count -eq 516) 'Existing incomplete V8.1 payload copy.'
 Need ((Get-ChildItem (Join-Path $dst 'assets') -Recurse -File).Count -eq 688) 'Existing incomplete V8.1 asset copy.'
 $dstTxHash=GetSha (Join-Path $dst $txRel)
 Need ((GetSha (Join-Path $dst $gearRel)) -eq $srcGearHash -and (GetSha (Join-Path $dst $intRel)) -eq $srcIntHash) 'Existing V8.1 Gearbox/INT copy differs from original V8 sources.'
 if($dstTxHash -eq $srcTxHash){Write-Output 'RESUME=validated V8 source copy; TX=SOURCE'}else{Write-Output 'RESUME=TX remap candidate; every drivetrain_speed point will be checked before continuing'}
}
$payload=Join-Path $dst '_package_payload';$payloadBank=Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank';$stringsBank=Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
Need ((Get-ChildItem $payload -Recurse -File).Count -eq 516 -and (GetSha $stringsBank) -eq $srcStringsHash) 'V8 payload copy mismatch.'
Write-Output "SOURCE_V8=PASS SHA256=$srcPkgHash PAYLOAD=516"
Write-Output 'TRANSMISSION REMAP 0..270 -> 90..300; LOOP=270'
$txPath=Join-Path $dst $txRel;$txd=X $txPath;$txo=O $txd
$srcTxd=X (Join-Path $src $txRel);$srcTxo=O $srcTxd
$srcPd=X (Join-Path $src $presetRel);$srcGp=$srcPd.SelectSingleNode("/objects/object[@class='GameParameter' and @id='$speed']")
$pd=X (Join-Path $dst $presetRel);$gp=$pd.SelectSingleNode("/objects/object[@class='GameParameter' and @id='$speed']")
Need ($null -ne $srcGp -and (V $srcGp 'minimum') -eq '110' -and (V $srcGp 'maximum') -eq '410' -and (V $srcGp 'initialValue') -eq '150') 'V8 source drivetrain_speed preset is not the expected 110..410 / 150 baseline.'
Need ($null -ne $gp) 'V8.1 drivetrain_speed preset is missing.'
$oldInitial=[double](V $srcGp 'initialValue');$sourceCurves=CurveList $srcTxd $speed;$curves=CurveList $txd $speed
$vol=@($sourceCurves|Where-Object{$_.Owner -eq 'volume'}).Count;$pitch=@($sourceCurves|Where-Object{$_.Owner -eq 'pitch'}).Count
Need ($sourceCurves.Count -eq 312 -and $curves.Count -eq 312 -and $vol -eq 162 -and $pitch -eq 150) "Unexpected TX curve inventory: source=$($sourceCurves.Count) target=$($curves.Count) volume=$vol pitch=$pitch"
$txNeedsMap=($dstTxHash -eq $srcTxHash)
if($txNeedsMap){Need ((V $gp 'minimum') -eq '110' -and (V $gp 'maximum') -eq '410' -and (V $gp 'initialValue') -eq '150') 'Unmapped TX XML has a non-baseline drivetrain_speed preset.'}
else{Need (([math]::Abs([double](V $gp 'minimum')-90)-lt 0.002) -and ([math]::Abs([double](V $gp 'maximum')-300)-lt 0.002) -and ([math]::Abs([double](V $gp 'initialValue')-(90+($oldInitial*(210.0/270.0))))-lt 0.002)) 'Existing TX remap candidate has an unexpected drivetrain_speed preset.'}
$targetCurves=@{};foreach($c in $curves){$targetCurves[$c.Id]=$c}
$points=0;$oldXMin=[double]::PositiveInfinity;$oldXMax=[double]::NegativeInfinity
foreach($c in $sourceCurves){
 $tc=$targetCurves[$c.Id];Need ($null -ne $tc -and $tc.Owner -eq $c.Owner -and $tc.Points.Count -eq $c.Points.Count) "TX curve structure changed: $($c.Id)"
 for($i=0;$i -lt $c.Points.Count;$i++){
  $pointId=$c.Points[$i];Need ($tc.Points[$i] -eq $pointId) "TX point ordering changed: $($c.Id)/$i"
  $sourceX=[double](V $srcTxo[$pointId] 'position');$oldXMin=[math]::Min($oldXMin,$sourceX);$oldXMax=[math]::Max($oldXMax,$sourceX)
  $pt=$txo[$pointId]
  if($txNeedsMap){SetXmlValue $pt 'position' (90+($sourceX*(210.0/270.0))).ToString('0.##########',[Globalization.CultureInfo]::InvariantCulture)}
  else{$expected=90+($sourceX*(210.0/270.0));$actual=[double](V $pt 'position');Need ([math]::Abs($actual-$expected)-lt 0.000002) "Existing TX remap point mismatch: $pointId expected=$expected actual=$actual"}
  $points++
 }
}
if($txNeedsMap){
 SetXmlValue $gp 'minimum' '90';SetXmlValue $gp 'maximum' '300';SetXmlValue $gp 'initialValue' (90+($oldInitial*(210.0/270.0))).ToString('0.##########',[Globalization.CultureInfo]::InvariantCulture)
 SX $txd $txPath;SX $pd (Join-Path $dst $presetRel)
 Write-Output 'TRANSMISSION_REMAP=APPLIED'
}else{Write-Output 'TRANSMISSION_REMAP=RESUMED; all 27,627 source-derived point positions validated'}
$txd=X $txPath;$txo=O $txd
$full=@($txd.SelectNodes('/objects/object[@class="SingleSound"]')|Where-Object{(V $_ 'start') -eq '0' -and (V $_ 'length') -eq '350' -and (V $_ 'looping') -eq 'true'})
Need ($full.Count -eq 3) "Expected three full-span 0..350 TX loops, found $($full.Count)."
foreach($sound in $full){
 $audioRefs=@($sound.SelectNodes("relationship[@name='audioFile']/destination"));Need ($audioRefs.Count -eq 1) 'Full-range transmission loop must reference exactly one AudioFile.';$audioId=$audioRefs[0].InnerText.Trim();$audioPath=Join-Path (Join-Path $dst 'metadata\AudioFile') ($audioId+'.xml')
 Need (Test-Path $audioPath) 'Full-range transmission loop AudioFile metadata missing.'
 $audio=X $audioPath;$asset=$audio.SelectSingleNode('/objects/object[@class="AudioFile"]/property[@name="assetPath"]/value');$duration=$audio.SelectSingleNode('/objects/object[@class="AudioFile"]/property[@name="length"]/value')
 Need ($asset.InnerText -match 'transmission' -and [double]$duration.InnerText -eq 64) 'Expected 64-second transmission loop asset not found.'
 SetXmlValue $sound 'length' '270'
}$txSpatial=@($txd.SelectNodes('/objects/object[@class="SpatialiserEffect"]'));Need ($txSpatial.Count -eq 1) 'TX Spatialiser missing/duplicated.';SetXmlValue $txSpatial[0] 'extentMode' '0';SX $txd $txPath
Write-Output "TRANSMISSION_SOURCE=PASS CURVES=$($curves.Count) VOLUME=$vol PITCH=$pitch POINTS=$points PRESET=90..300 INITIAL=$((90+($oldInitial*(210.0/270.0)))) LOOP=270"

Write-Output 'INT SMOOTHING: SIX SHARED GROUPTRACK RPM STEPS'
$intPath=Join-Path $dst $intRel;$intd=X $intPath;$into=O $intd
$center=(3747.763+3748.827)/2.0;$half=50.0;$start=$center-$half;$end=$center+$half;$intChanges=@()
foreach($cid in $intIds){
 $c=$into[$cid];Need ($null -ne $c -and $c.GetAttribute('class') -eq 'AutomationCurve') "Missing INT curve $cid"
 Need ((D $c 'parameter') -contains '{fb45dd54-50fe-4584-971e-f20d769979d5}') "INT curve $cid is not rpms-driven"
 $rel=$c.SelectSingleNode("relationship[@name='automationPoints']");$rows=@();foreach($id in (D $c 'automationPoints')){$pt=$into[$id];$rows+=,[pscustomobject]@{Id=$id;X=[double](V $pt 'position');Y=[double](V $pt 'value')}}
 Need ($rows.Count -eq 11) "INT curve $cid point count changed ($($rows.Count))"
 $a=@($rows|Where-Object{[math]::Abs($_.X-3747.763)-lt 0.01 -and $_.Y-eq -80});$b=@($rows|Where-Object{[math]::Abs($_.X-3748.827)-lt 0.01 -and $_.Y-eq 0})
 Need ($a.Count -eq 1 -and $b.Count -eq 1) "INT curve $cid sharp edge did not match audited source"
 SetXmlValue $into[$a[0].Id] 'position' $start.ToString('0.######',[Globalization.CultureInfo]::InvariantCulture)
 SetXmlValue $into[$b[0].Id] 'position' $end.ToString('0.######',[Globalization.CultureInfo]::InvariantCulture)
 $newIds=@()
 foreach($r in @(@{T=0.25;Y='-67.5'},@{T=0.5;Y='-40'},@{T=0.75;Y='-12.5'})){
   $id='{'+[guid]::NewGuid().ToString()+'}';$x=$start+(($end-$start)*$r.T)
   $obj=$intd.CreateElement('object');$obj.SetAttribute('class','AutomationPoint');$obj.SetAttribute('id',$id)
   Prop $intd $obj 'position' $x.ToString('0.######',[Globalization.CultureInfo]::InvariantCulture);Prop $intd $obj 'value' $r.Y
   [void]$intd.SelectSingleNode('/objects').AppendChild($obj);$newIds+=$id
 }
 $ids=@((D $c 'automationPoints')+$newIds);$ordered=@($ids|ForEach-Object{$id=$_;$obj=$into[$id];if($newIds -contains $id){$obj=$intd.SelectSingleNode("/objects/object[@id='$id']")};[pscustomobject]@{Id=$id;X=[double](V $obj 'position')}}|Sort-Object X)
 foreach($n in @($rel.SelectNodes('destination'))){[void]$rel.RemoveChild($n)}
 foreach($row in $ordered){$n=$intd.CreateElement('destination');$n.InnerText=$row.Id;[void]$rel.AppendChild($n)}
 $intChanges+=,[pscustomobject]@{curve_id=$cid;old_start=3747.763;old_end=3748.827;old_delta_db=80;new_start=[math]::Round($start,3);new_end=[math]::Round($end,3);new_points=5;new_point_count=14}
}
SX $intd $intPath
$intChanges|Export-Csv (Join-Path $dst 'int_smooth_changes.csv') -NoTypeInformation -Encoding UTF8
Write-Output "INT=PASS SMOOTHED=$($intChanges.Count) RANGE=$([math]::Round($start,3))..$([math]::Round($end,3))RPM"
Write-Output 'GEARBOX: STOCK CONDITION / PROXY / V8 MAPPING GATES'
$gd=X (Join-Path $dst $gearRel);$go=O $gd;$stock=X $stockGear
$stockMulti=@($stock.SelectNodes('/objects/object[@class="MultiSound"]'))
$gate1=($stockMulti.Count -eq 2)
foreach($m in $stockMulti){$refs=D $m 'triggerConditions';if($refs.Count -ne 1){$gate1=$false;continue};$c=$stock.SelectSingleNode("/objects/object[@id='$($refs[0])']");if($null -eq $c -or $c.GetAttribute('class') -ne 'ParameterCondition' -or (V $c 'minimum') -ne '1.5' -or (V $c 'maximum') -ne '2.5' -or (V $c 'isInverted') -ne 'true' -or (D $c 'parameter') -notcontains $gearPreset){$gate1=$false}}
$gate2=$true
foreach($presetId in @($upPreset,$dnPreset)){$p=$null;foreach($q in $stock.SelectNodes('/objects/object[@class="ParameterProxy"]')){if((D $q 'preset') -contains $presetId){$p=$q;break}};if($null -eq $p){$gate2=$false;continue};$ms=@((D $p 'modules'|ForEach-Object{$stock.SelectSingleNode("/objects/object[@id='$_' and @class='MultiSound']")} )|Where-Object{$null -ne $_});if($ms.Count -ne 1){$gate2=$false}}
$gate2v8=$true
foreach($x in @(@{Proxy=$upProxy;Preset=$upPreset;Multi=$upMulti},@{Proxy=$dnProxy;Preset=$dnPreset;Multi=$dnMulti})){$p=$go[$x.Proxy];if($null -eq $p -or (D $p 'preset') -notcontains $x.Preset -or (D $p 'modules') -notcontains $x.Multi){$gate2v8=$false}}
foreach($id in @($upMulti,$dnMulti)){$m=$go[$id];if($null -eq $m -or $m.GetAttribute('class') -ne 'MultiSound' -or (D $m 'sounds').Count -ne 4 -or (V $m 'volume') -ne '3' -or (D $m 'triggerConditions').Count -ne 0){$gate2v8=$false}}
$candidate=($gate1 -and $gate2 -and $gate2v8)
$gearProxyId=$null;$gearCondIds=@()
if($candidate){
 $gearProxyId='{'+[guid]::NewGuid().ToString()+'}';$p=$gd.CreateElement('object');$p.SetAttribute('class','ParameterProxy');$p.SetAttribute('id',$gearProxyId);[void](Rel $gd $p 'preset' @($gearPreset));[void]$gd.SelectSingleNode('/objects').AppendChild($p)
 $paramRel=$gd.SelectSingleNode('/objects/object[@class="Event"]/relationship[@name="parameters"]');$n=$gd.CreateElement('destination');$n.InnerText=$gearProxyId;[void]$paramRel.AppendChild($n)
 foreach($mid in @($upMulti,$dnMulti)){$cid='{'+[guid]::NewGuid().ToString()+'}';$gearCondIds+=$cid;$c=$gd.CreateElement('object');$c.SetAttribute('class','ParameterCondition');$c.SetAttribute('id',$cid);Prop $gd $c 'minimum' '1.5';Prop $gd $c 'maximum' '2.5';Prop $gd $c 'isInverted' 'true';[void](Rel $gd $c 'parameter' @($gearPreset));[void]$gd.SelectSingleNode('/objects').AppendChild($c);[void](Rel $gd $go[$mid] 'triggerConditions' @($cid))}
}else{Write-Output "GEARBOX_SOURCE_GATE=FAIL stock_condition=$gate1 stock_proxy=$gate2 v8_mapping=$gate2v8; using unconditional"}
$gs=@($gd.SelectNodes('/objects/object[@class="SpatialiserEffect"]'));Need ($gs.Count -eq 1) 'Gearbox Spatialiser missing/duplicated.';SetXmlValue $gs[0] 'extentMode' '0';SX $gd (Join-Path $dst $gearRel)
$script:ace=$ace;$script:dst=$dst;$script:txRel=$txRel;$script:gearRel=$gearRel;$script:presetRel=$presetRel;$script:speed=$speed;$script:gearPreset=$gearPreset;$script:upMulti=$upMulti;$script:dnMulti=$dnMulti
$txExpected=X (Join-Path $dst $txRel);$txExpectedObjects=O $txExpected
function RemoveGearCondition {
 $d=X (Join-Path $script:dst $script:gearRel);$root=$d.SelectSingleNode('/objects/object[@class="Event"]');$pr=$root.SelectSingleNode("relationship[@name='parameters']")
 foreach($m in $d.SelectNodes('/objects/object[@class="MultiSound"]')){$r=$m.SelectSingleNode("relationship[@name='triggerConditions']");if($r){[void]$m.RemoveChild($r)}}
 foreach($c in @($d.SelectNodes('/objects/object[@class="ParameterCondition"]'))){[void]$c.ParentNode.RemoveChild($c)}
 foreach($p in @($d.SelectNodes('/objects/object[@class="ParameterProxy"]'))){if((D $p 'preset') -contains $script:gearPreset){$id=$p.GetAttribute('id');foreach($n in @($pr.SelectNodes('destination')|Where-Object{$_.InnerText.Trim() -eq $id})){[void]$pr.RemoveChild($n)};[void]$p.ParentNode.RemoveChild($p)}}
 SX $d (Join-Path $script:dst $script:gearRel)
}
function BuildBank {
 if(Test-Path $script:fmod){Remove-Item $script:fmod -Recurse -Force}
 $had=Test-Path Env:ACECONV_BANK_VORBIS;$old=$env:ACECONV_BANK_VORBIS;$env:ACECONV_BANK_VORBIS='0.8'
 try{& $script:ace fmodbank $script:dst $script:fmod *> (Join-Path $script:dst 'fmodbank_build.log');$code=$LASTEXITCODE}finally{if($had){$env:ACECONV_BANK_VORBIS=$old}else{Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue}}
 Need ($code -eq 0) "aceconv fmodbank failed: $code"
 $built=Get-ChildItem $script:fmod -Recurse -File|Where-Object{$_.Name -eq 'master_bank_template.bank'}|Select-Object -First 1
 Need ($null -ne $built -and $built.Length -gt 0) 'aceconv output master_bank_template.bank missing.'
 Copy-Item $built.FullName (Join-Path $script:dst '_bank\master_bank_template.bank') -Force
 Copy-Item $built.FullName $script:payloadBank -Force
}
function BankDecompile {
 foreach($p in @($script:stage,$script:bankPkg,$script:dec)){if(Test-Path $p){Remove-Item $p -Recurse -Force}}
 $sfx=Join-Path $script:stage 'content\sfx';New-Item -ItemType Directory -Path $sfx -Force|Out-Null
 Copy-Item $script:payloadBank (Join-Path $sfx 'master_bank.bank');Copy-Item $script:stringsBank (Join-Path $sfx 'master_bank.strings.bank')
 $old=$env:ACECONV_BANK_VORBIS;$had=Test-Path Env:ACECONV_BANK_VORBIS;$env:ACECONV_BANK_VORBIS='0.8'
 try{& $script:ace pack $script:stage $script:bankPkg *> (Join-Path $script:dst 'bank_only_pack.log');$pc=$LASTEXITCODE}finally{if($had){$env:ACECONV_BANK_VORBIS=$old}else{Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue}}
 Need ($pc -eq 0) "Bank-only pack failed: $pc"
 & $script:ace fmod-decompile $script:bankPkg 'master_bank' $script:dec *> (Join-Path $script:dst 'bank_decompile.log');Need ($LASTEXITCODE -eq 0) "Bank decompile failed: $LASTEXITCODE"
}
function VerifyCompiled([bool]$conditional){
 $td=X (Join-Path $script:dec $script:txRel);$to=O $td;$pd=X (Join-Path $script:dec $script:presetRel);$gp=$pd.SelectSingleNode("/objects/object[@class='GameParameter' and @id='$script:speed']")
 Need ($null -ne $gp -and [math]::Abs([double](V $gp 'minimum')-90)-lt 0.002 -and [math]::Abs([double](V $gp 'maximum')-300)-lt 0.002 -and [math]::Abs([double](V $gp 'initialValue')-206.666667)-lt 0.002) 'Compiled drivetrain_speed preset mismatch.'
 $cs=CurveList $td $script:speed;Need ($cs.Count -eq 312) "Compiled TX curve count $($cs.Count) !=312"
 foreach($c in $cs){$orig=$script:txExpectedObjects[$c.Id];$a=D $orig 'automationPoints';$b=$c.Points;Need ($a.Count -eq $b.Count) "Compiled TX point count mismatch $($c.Id)";for($i=0;$i-lt$a.Count;$i++){$want=[double](V $script:txExpectedObjects[$a[$i]] 'position');$got=[double](V $to[$b[$i]] 'position');Need ([math]::Abs($want-$got)-lt 0.003) "Compiled TX position mismatch $($c.Id)/$i"}}
 $loops=@($td.SelectNodes('/objects/object[@class="SingleSound"]')|Where-Object{(V $_ 'start') -eq '0' -and [math]::Abs([double](V $_ 'length')-270)-lt 0.002 -and (V $_ 'looping') -eq 'true'});Need ($loops.Count -eq 3) 'Compiled TX loop270 mismatch.'
 $ts=@($td.SelectNodes('/objects/object[@class="SpatialiserEffect"]'));Need ($ts.Count -eq 1 -and (V $ts[0] 'extentMode') -eq '0') 'Compiled TX extentMode is not AUTO.'
 $gd=X (Join-Path $script:dec $script:gearRel);$ms=@($gd.SelectNodes('/objects/object[@class="MultiSound"]'));Need ($ms.Count -eq 2) 'Compiled Gearbox MultiSound count mismatch.'
 foreach($m in $ms){Need ((D $m 'sounds').Count -eq 4 -and (V $m 'volume') -eq '3') 'Compiled Gearbox MultiSound content/gain mismatch.'}
 $conds=@($gd.SelectNodes('/objects/object[@class="ParameterCondition"]'));$trs=@($gd.SelectNodes('/objects/object/relationship[@name="triggerConditions"]'))
 if($conditional){Need ($conds.Count -eq 2 -and $trs.Count -eq 2) 'Compiled conditional Gearbox trigger inventory mismatch.';foreach($m in $ms){$r=D $m 'triggerConditions';Need ($r.Count -eq 1) 'Compiled Gearbox MultiSound not singly conditioned.';$c=$gd.SelectSingleNode("/objects/object[@id='$($r[0])']");Need ($null -ne $c -and (V $c 'minimum') -eq '1.5' -and (V $c 'maximum') -eq '2.5' -and (V $c 'isInverted') -eq 'true' -and (D $c 'parameter') -contains $script:gearPreset) 'Compiled Gearbox condition properties mismatch.'}}else{Need ($conds.Count -eq 0 -and $trs.Count -eq 0) 'Gearbox fallback is not unconditional.'}
 $ss=@($gd.SelectNodes('/objects/object[@class="SpatialiserEffect"]'));Need ($ss.Count -eq 1 -and (V $ss[0] 'extentMode') -eq '0') 'Compiled Gearbox extentMode is not AUTO.'
 return [pscustomobject]@{curves=$cs.Count;points=($cs|ForEach-Object{$_.Points.Count}|Measure-Object -Sum).Sum;conditions=$conds.Count;spatialiser='AUTO';loop=270}
}
$script:fmod=$fmod;$script:stage=$stage;$script:bankPkg=$bankPkg;$script:dec=$dec;$script:payloadBank=$payloadBank;$script:stringsBank=$stringsBank
$script:txExpectedObjects=$txo
Write-Output 'COMPILE AND INDEPENDENTLY VERIFY FMOD BANK'
$conditional=$candidate
try{
 BuildBank;BankDecompile;$compiled=VerifyCompiled $conditional
}catch{
 $why=$_.Exception.Message
 if($conditional){Write-Output "GEARBOX_COMPILED_GATE=FAIL $why; fallback to unconditional";RemoveGearCondition;$conditional=$false;BuildBank;BankDecompile;$compiled=VerifyCompiled $false}
 else{throw}
}
$gearMode=if($conditional){'CONDITIONAL_GEAR_1P5_2P5_INVERTED'}else{'UNCONDITIONAL_FALLBACK'}
$gearGate=[ordered]@{stock_gear_condition=$gate1;stock_proxy_mapping=$gate2;v8_proxy_mapping=$gate2v8;compiled_gate=$conditional;result=$(if($conditional){'PASS_3_OF_3'}else{'UNCONDITIONAL_FALLBACK'})}
$gearGate|ConvertTo-Json -Depth 8|Set-Content (Join-Path $dst 'gearbox_three_gate_report.json') -Encoding UTF8
Write-Output "GEARBOX=$gearMode SOURCE_GATES=$gate1/$gate2/$gate2v8 COMPILED=$($compiled.conditions)"

Write-Output 'ACEconv PACK PREVIEW'
$oldVorbis=$env:ACECONV_BANK_VORBIS;$hadVorbis=Test-Path Env:ACECONV_BANK_VORBIS;$env:ACECONV_BANK_VORBIS='0.8'
try{& $ace pack $payload $preview *> (Join-Path $dst 'pack.log');$packCode=$LASTEXITCODE}finally{if($hadVorbis){$env:ACECONV_BANK_VORBIS=$oldVorbis}else{Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue}}
Need ($packCode -eq 0 -and (Test-Path $preview)) "aceconv pack failed: $packCode"
$packageHash=GetSha $preview;$packageBytes=(Get-Item $preview).Length

Write-Output 'CHECK-CAR V8 VS V8.1'
& $ace check-car $srcPkg *> (Join-Path $dst 'check-car_v8.txt');$baseCode=$LASTEXITCODE
& $ace check-car $preview *> (Join-Path $dst 'check-car_v8_1.txt');$newCode=$LASTEXITCODE
$baseDiag=@(Get-Content (Join-Path $dst 'check-car_v8.txt')|Where-Object{$_ -match '^\s*(ERROR|warn)\b'}|ForEach-Object{$_.Trim()}|Sort-Object)
$newDiag=@(Get-Content (Join-Path $dst 'check-car_v8_1.txt')|Where-Object{$_ -match '^\s*(ERROR|warn)\b'}|ForEach-Object{$_.Trim()}|Sort-Object)
$diagDiff=@(Compare-Object $baseDiag $newDiag -CaseSensitive)
if($diagDiff.Count -eq 0){'No diagnostic differences from V8.'|Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8}else{$diagDiff|Format-Table|Out-String|Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8}
Need ($baseCode -eq $newCode -and $diagDiff.Count -eq 0) "check-car mismatch V8/V8.1 exit=$baseCode/$newCode differences=$($diagDiff.Count)"

Write-Output 'ACEconv ROUNDTRIP AND FILE HASH COMPARISON'
& $ace unpack $preview $round *> (Join-Path $dst 'unpack.log');Need ($LASTEXITCODE -eq 0) "aceconv unpack failed: $LASTEXITCODE"
function FileMap([string]$root){$m=@{};foreach($f in Get-ChildItem -LiteralPath $root -File -Recurse){$rel=$f.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\');$m[$rel]=GetSha $f.FullName};return ,$m}
$payloadMap=FileMap $payload;$roundMap=FileMap $round
$missing=@($payloadMap.Keys|Where-Object{-not $roundMap.ContainsKey($_)})
$extra=@($roundMap.Keys|Where-Object{-not $payloadMap.ContainsKey($_)})
$mismatch=@($payloadMap.Keys|Where-Object{$roundMap.ContainsKey($_)-and $payloadMap[$_] -ne $roundMap[$_]})
Need ($payloadMap.Count -eq 516 -and $roundMap.Count -eq 516 -and $missing.Count -eq 0 -and $extra.Count -eq 0 -and $mismatch.Count -eq 0) "Roundtrip mismatch payload=$($payloadMap.Count) output=$($roundMap.Count) missing=$($missing.Count) extra=$($extra.Count) hash=$($mismatch.Count)"
$roundInfo=[ordered]@{result='PASS';files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;package_sha256=$packageHash}
$roundInfo|ConvertTo-Json -Depth 8|Set-Content (Join-Path $dst 'roundtrip_report.json') -Encoding UTF8
$compiled=VerifyCompiled $conditional
Write-Output "CHECK_CAR=PASS EXIT=$baseCode/$newCode DIFF=$($diagDiff.Count)"
Write-Output "ROUNDTRIP=PASS FILES=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"
Write-Output 'COMPILED INT SMOOTHING CHECK'
$ic=X (Join-Path $dec $intRel);$io=O $ic
foreach($cid in $intIds){$c=$io[$cid];Need ($null -ne $c) "Compiled INT curve missing $cid";$rows=@();foreach($id in (D $c 'automationPoints')){$p=$io[$id];$rows+=,[pscustomobject]@{X=[double](V $p 'position');Y=[double](V $p 'value')}};$rows=@($rows|Sort-Object X);Need ($rows.Count -eq 14) "Compiled INT curve $cid has $($rows.Count) points";Need ([math]::Abs($rows[8].X-($center-$half)) -lt 0.002 -and $rows[8].Y -eq -80) "INT ramp start mismatch $cid";Need ([math]::Abs($rows[9].X-($center-25)) -lt 0.002 -and [math]::Abs($rows[9].Y+67.5) -lt 0.002) "INT ramp point 1 mismatch $cid";Need ([math]::Abs($rows[10].X-$center) -lt 0.002 -and [math]::Abs($rows[10].Y+40) -lt 0.002) "INT ramp midpoint mismatch $cid";Need ([math]::Abs($rows[11].X-($center+25)) -lt 0.002 -and [math]::Abs($rows[11].Y+12.5) -lt 0.002) "INT ramp point 3 mismatch $cid";Need ([math]::Abs($rows[12].X-($center+$half)) -lt 0.002 -and $rows[12].Y -eq 0) "INT ramp end mismatch $cid"}
Write-Output 'INT_COMPILED=PASS CURVES=6 POINTS_EACH=14 SMOOTHSTEP=100RPM'

Need ((GetSha $srcPkg) -eq $srcPkgHash -and (GetSha (Join-Path $src $txRel)) -eq $srcTxHash -and (GetSha (Join-Path $src $gearRel)) -eq $srcGearHash -and (GetSha (Join-Path $src $intRel)) -eq $srcIntHash) 'Original V8 inputs changed during build.'
$manifest=[ordered]@{
 version='V8.1';base_version='V8';built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK');source_v8_preview_sha256=$srcPkgHash;build_tool=$ace;aceconv_bank_vorbis='0.8'
 transmission=[ordered]@{source_domain='0..270';target_domain='90..300';formula='new_x=90+old_x*(210/270)';preset_minimum=90;preset_maximum=300;initial_old=$oldInitial;initial_new=206.6666667;curves=$curves.Count;volume_curves=$vol;pitch_curves=$pitch;control_points=$points;source_curve_x_range="$oldXMin..$oldXMax";full_range_loop_length=270;looping=$true;compiled_gate='PASS'}
 int_smoothing=[ordered]@{curves_smoothed=$intChanges.Count;curve_ids=$intIds;source_edge='3747.763..3748.827 RPM / -80..0 dB';new_ramp="$([math]::Round($start,3))..$([math]::Round($end,3)) RPM";points_db='-80,-67.5,-40,-12.5,0';single_sound_edges_modified=0;compiled_gate='PASS'}
 gearbox=[ordered]@{mode=$gearMode;gear_parameter=$gearPreset;minimum=1.5;maximum=2.5;inverted=$true;multisounds=2;sounds_each=4;parent_volume_db=3;three_gate_verification=$gearGate;compiled_gate='PASS'}
 spatialiser=[ordered]@{transmission='AUTO';gearbox='AUTO';serialized_extentMode=0;compiled_gate='PASS'}
 payload=[ordered]@{files=$payloadMap.Count;bank_sha256=(GetSha $payloadBank);strings_bank_sha256=(GetSha $stringsBank);strings_bank_unchanged=((GetSha $stringsBank)-eq $srcStringsHash)}
 check_car=[ordered]@{v8_exit=$baseCode;v8_1_exit=$newCode;v8_diagnostic_lines=$baseDiag.Count;v8_1_diagnostic_lines=$newDiag.Count;differences=$diagDiff.Count;result='PASS'}
 roundtrip=[ordered]@{files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;result='PASS'}
 compiled_bank=[ordered]@{bank_only_pack_decompile='PASS';transmission_curves='PASS';transmission_loop='PASS';int_smoothing='PASS';gearbox=$gearMode;spatialiser='PASS'}
 package=[ordered]@{path=$preview;bytes=$packageBytes;sha256=$packageHash};installed=$false;runtime_auditioned=$false
}
$manifest|ConvertTo-Json -Depth 24|Set-Content (Join-Path $dst 'V8.1_manifest.json') -Encoding UTF8
$report=@('# Ferrari SF-25 Sound Edition V8.1 驗證報告','',('日期：'+(Get-Date).ToString('yyyy-MM-dd')+' Asia/Taipei'),'基底：V8 專案與 V8 Preview；來源 V8 雜湊於建置後再次核對。','',
'## INT 平滑','',
'六條 GroupTrack RPM 音量曲線原本在 3747.763–3748.827 RPM 之間，於 1.064 RPM 內由 -80 dB 跳至 0 dB。V8.1 改為 3698.295–3798.295 RPM 的 100 RPM 五點 smoothstep 近似曲線，控制點為 -80、-67.5、-40、-12.5、0 dB。','其他 INT 曲線及 SingleSound 素材淡入淡出未修改。','',
'## Transmission','',
'312 條 drivetrain_speed 自動化曲線依 new_x=90+old_x×(210/270) 映射，來源 0–270 對應目標 90–300；GameParameter 最小/最大值設為 90/300，初始值 150 映射為 206.666667。','三個 64 秒全範圍 loop 的 SingleSound 長度由 350 設為 270，looping=true。高於來源 270 的控制點按同一公式保留在參數上限之外。','',
'## Gearbox','',('Gearbox 狀態：'+$gearMode+'。來源齒輪條件、原始 proxy 對應及 V8 proxy 對應均記錄於 gearbox_three_gate_report.json；編譯 Bank 再次核對。'),'條件規則為 gear 1.5–2.5 且反向；條件驗證不完整時回退為無條件播放。','',
'## Spatialiser','', 'Transmission 與 Gearbox 的 extentMode 均設為 AUTO（序列化值 0），並在獨立 Bank 反編譯後確認。','',
'## 封裝','',('Preview：'+$preview),('大小：'+$packageBytes+' bytes'),('SHA-256：'+$packageHash),('check-car：V8/V8.1 exit '+$baseCode+'/'+$newCode+'，診斷差異 '+$diagDiff.Count),('aceconv roundtrip：'+$roundMap.Count+' 檔，missing 0、extra 0、SHA mismatch 0。'),'Bank-only pack/decompile 與編譯後 metadata 驗證均通過。','未安裝；未執行遊戲內播放或聽感測試。')
$report|Set-Content (Join-Path $dst 'V8.1_verified_report_zh-TW.md') -Encoding UTF8
$gate=@('# V8.1 Gate 表','','| 項目 | 規則 | 結果 | 判定 |','|---|---|---|---|',('| Transmission | 0..270 → 90..300 | {0} curves / {1} points | PASS |' -f $curves.Count,$points),'| Transmission loop | 全域 loop 長度 270 | looping=true | PASS |',('| INT smooth | 六條群組曲線 | 100 RPM / 5 點 smoothstep | PASS |' -f $intChanges.Count),('| Gearbox | 三重核對，不符時無條件 | {0} | PASS |' -f $gearMode),'| Spatialiser | TX / Gearbox AUTO | compiled metadata verified | PASS |',('| Roundtrip | 516 files | 0 missing / 0 extra / 0 hash mismatch | PASS |' -f $roundMap.Count),('| check-car | 與 V8 無診斷差異 | {0} differences | PASS |' -f $diagDiff.Count),'| Install | 不安裝 | false | PASS |')
$gate|Set-Content (Join-Path $dst 'V8.1_gate_table_zh-TW.md') -Encoding UTF8
$log=@('Ferrari SF-25 Sound Edition V8.1 Preview',('V8 preview SHA256: '+$srcPkgHash),('Package: '+$preview),('Package bytes: '+$packageBytes),('Package SHA256: '+$packageHash),('Bank SHA256: '+(GetSha $payloadBank)),('Strings SHA256: '+(GetSha $stringsBank)),('TX: 0..270=>90..300; 312 curves; loop270.'),('INT: six curves eased over 100 RPM.'),('Gearbox: '+$gearMode),('Spatialiser: AUTO / AUTO.'),('check-car: '+$baseCode+'/'+$newCode+' diff='+$diagDiff.Count),('Roundtrip: '+$roundMap.Count+' files; missing0 extra0 sha256_mismatch0.'),'Installed=false','In-game audition=false')
$log|Set-Content (Join-Path $dst 'build_log.txt') -Encoding UTF8
Write-Output 'CREATE V8.1 VERSION ARCHIVE AND VERIFY SHA256SUMS'
$buildScript=Join-Path $w 'build_sf25_audiofix_v8_1.ps1'
New-Item -ItemType Directory -Path $archive -Force|Out-Null
$archiveNames=@((Split-Path -Leaf $preview),'master_bank.bank','master_bank.strings.bank','V8.1_manifest.json','V8.1_verified_report_zh-TW.md','V8.1_gate_table_zh-TW.md','build_log.txt','build_sf25_audiofix_v8_1.ps1','int_smooth_changes.csv','gearbox_three_gate_report.json','roundtrip_report.json','check-car_v8.txt','check-car_v8_1.txt','check-car_diff.txt','fmodbank_build.log','pack.log','unpack.log','bank_only_pack.log','bank_decompile.log')
foreach($name in $archiveNames){$from=if($name -eq (Split-Path -Leaf $preview)){$preview}elseif($name -eq 'master_bank.bank'){$payloadBank}elseif($name -eq 'master_bank.strings.bank'){$stringsBank}elseif($name -eq 'build_sf25_audiofix_v8_1.ps1'){$buildScript}else{Join-Path $dst $name};Need (Test-Path $from) "Missing archive input $from";Copy-Item $from $archive -Force}
$archiveRows=@();foreach($f in Get-ChildItem $archive -File|Sort-Object Name){$archiveRows+=,[pscustomobject]@{file=$f.Name;bytes=$f.Length;sha256=(GetSha $f.FullName)}}
[ordered]@{version='V8.1';base_version='V8';archive_path=$archive;created_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK');source_v8_preview_sha256=$srcPkgHash;preview_sha256=$packageHash;files=$archiveRows;installed=$false}|ConvertTo-Json -Depth 16|Set-Content (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$sumLines=@();foreach($f in Get-ChildItem $archive -File|Where-Object{$_.Name -ne 'SHA256SUMS.txt'}|Sort-Object Name){$sumLines+=(GetSha $f.FullName)+'  '+$f.Name};$sumLines|Set-Content (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII
$bad=@();foreach($line in Get-Content (Join-Path $archive 'SHA256SUMS.txt')){if($line -match '^([A-Fa-f0-9]{64})  (.+)$'){$want=$Matches[1].ToUpperInvariant();$path=Join-Path $archive $Matches[2];if(-not(Test-Path $path)-or(GetSha $path)-ne $want){$bad+=$Matches[2]}}else{$bad+='invalid checksum line'}}
Need ($bad.Count -eq 0) "Archive SHA256 verification failed: $($bad -join ', ')"
Need ((GetSha $srcPkg) -eq $srcPkgHash -and (GetSha (Join-Path $src $txRel)) -eq $srcTxHash -and (GetSha (Join-Path $src $gearRel)) -eq $srcGearHash -and (GetSha (Join-Path $src $intRel)) -eq $srcIntHash) 'Original V8 source changed.'
Write-Output '--- V8.1 BUILD COMPLETE ---'
Write-Output "TRANSMISSION=PASS DOMAIN=0..270_TO_90..300 CURVES=$($curves.Count) POINTS=$points LOOP=270"
Write-Output "INT=PASS SMOOTHED=$($intChanges.Count) RANGE=$([math]::Round($start,3))..$([math]::Round($end,3))RPM"
Write-Output "GEARBOX=PASS MODE=$gearMode GATES=$gate1/$gate2/$gate2v8/$($gearGate.compiled_gate)"
Write-Output 'SPATIALISER=PASS TRANSMISSION=AUTO GEARBOX=AUTO'
Write-Output "CHECK_CAR=PASS EXIT=$baseCode/$newCode DIFF=$($diagDiff.Count)"
Write-Output "ROUNDTRIP=PASS FILES=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"
Write-Output "PACKAGE=$preview BYTES=$packageBytes SHA256=$packageHash"
Write-Output "ARCHIVE=$archive FILES=$($archiveRows.Count) SUMS=$($sumLines.Count) VERIFIED=PASS MANIFEST_SHA256=$(GetSha (Join-Path $archive 'archive_manifest.json')) SUMS_SHA256=$(GetSha (Join-Path $archive 'SHA256SUMS.txt'))"
Write-Output 'INSTALLED=FALSE'





