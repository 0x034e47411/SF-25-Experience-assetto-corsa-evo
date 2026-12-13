$ErrorActionPreference='Stop'
$work=Join-Path (Get-Location).Path 'work'
$src=Join-Path $work 'sf25_audiofix_v8_project'
$srcPkg=Join-Path $work 'SF25_Experience_audiofix_v8_preview.kspkg'
$dst=Join-Path $work 'sf25_audiofix_v8_2_project'
$preview=Join-Path $work 'SF25_Experience_audiofix_v8_2_preview.kspkg'
$fmod=Join-Path $work 'sf25_audiofix_v8_2_fmodbank'
$round=Join-Path $work 'sf25_audiofix_v8_2_roundtrip'
$stage=Join-Path $work 'v8_2_bank_stage'
$bankPkg=Join-Path $work 'v8_2_bank_only.kspkg'
$dec=Join-Path $work 'v8_2_bank_decompiled'
$baseDec=Join-Path $work 'v8_bank_decompiled'
$baseRound=Join-Path $work 'sf25_audiofix_v8_roundtrip'
$archive='D:\SF-25 Experience\versions\V8.2'
$ace=Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$tx='metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$gear='metadata\Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$ext='metadata\Event\{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml'
$int='metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
$preset='metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
$speed='{16d083f2-76f7-4605-b2eb-52bdd8f44b31}'
$speedProxy='{cfffc66a-5b6d-40d1-9049-bc7223d10971}'
$up='{2eb71a9c-a5e7-4c60-ac44-39b2ddb5d4d3}'
$down='{e1114a56-0671-439c-8db1-255def67f71b}'
$upProxy='{aac40c39-f519-4c1f-88cf-baaecea38d4e}'
$downProxy='{7b6f8632-d40b-415a-893f-af463544b110}'
$txSpatial='{5fcc2c94-9a6b-4d0f-aa97-3b3a00a723ac}'
$gearSpatial='{ac381696-5486-4755-984e-51c919b1dc6d}'
$txMixer='{a274aa75-9c10-4674-9a36-767c27d86239}'
$leakCurve='{e3cc5229-fa80-4ed6-8274-eae8f1d118a2}'
function Need([bool]$b,[string]$m){if(-not $b){throw $m}}
function HashFile([string]$p){(Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToUpperInvariant()}
function M([string]$root){$m=@{};foreach($f in Get-ChildItem -LiteralPath $root -File -Recurse){$r=$f.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\');$m[$r]=HashFile $f.FullName};return ,$m}
function X([string]$p){$d=New-Object System.Xml.XmlDocument;$d.PreserveWhitespace=$true;$d.Load((Resolve-Path -LiteralPath $p));return $d}
function SX($d,[string]$p){$s=New-Object System.Xml.XmlWriterSettings;$s.Encoding=New-Object System.Text.UTF8Encoding($false);$s.Indent=$false;$s.NewLineHandling=[System.Xml.NewLineHandling]::None;$w=[System.Xml.XmlWriter]::Create($p,$s);try{$d.Save($w)}finally{$w.Dispose()}}
function O($d){$m=@{};foreach($o in $d.SelectNodes('/objects/object')){$m[$o.GetAttribute('id')]=$o};return ,$m}
function V($o,[string]$n){$v=$o.SelectSingleNode("property[@name='$n']/value");if($null -eq $v){throw "Missing $n on $($o.GetAttribute('id'))"};[string]$v.InnerText}
function S($o,[string]$n,[string]$v){$q=$o.SelectSingleNode("property[@name='$n']/value");if($null -eq $q){throw "Missing $n on $($o.GetAttribute('id'))"};$q.InnerText=$v}
function D($o,[string]$n){$r=$o.SelectSingleNode("relationship[@name='$n']");if($null -eq $r){return ,@()};$a=@();foreach($q in $r.SelectNodes('destination')){$a+=([string]$q.InnerText).Trim()};return ,$a}
function NormExtent([string]$p,[string]$id){$d=X $p;$o=$d.SelectSingleNode("/objects/object[@class='SpatialiserEffect' and @id='$id']");Need ($null -ne $o) "Spatialiser missing: $p";S $o 'extentMode' '__NORMALIZED__';$d.OuterXml}
function OnlyExtent([string]$a,[string]$b,[string]$id){Need ((NormExtent $a $id) -ceq (NormExtent $b $id)) "Unexpected XML changes beyond extentMode: $b"}
function CurveIds($d){$r=@();foreach($c in $d.SelectNodes('/objects/object[@class="AutomationCurve"]')){if((D $c 'parameter') -contains $speed){$r+=$c.GetAttribute('id')}};return ,$r}
function Diag([string]$p){@(Get-Content $p|Where-Object{$_ -match '^\s*(ERROR|warn)\b'}|ForEach-Object{$_.Trim()}|Sort-Object)}
Write-Output 'V8.2 PREFLIGHT'
foreach($p in @($src,$srcPkg,$ace,$baseDec,$baseRound,'work\verify_v8_gearbox_bank.py')){Need (Test-Path -LiteralPath $p) "Input missing: $p"}
foreach($p in @($dst,$preview,$fmod,$round,$stage,$bankPkg,$dec,$archive)){Need (-not(Test-Path -LiteralPath $p)) "Output exists; refusing overwrite: $p"}
$manifest=Get-Content (Join-Path $src 'V8_manifest.json') -Raw -Encoding UTF8|ConvertFrom-Json
$srcPkgHash=HashFile $srcPkg
Need ($srcPkgHash -eq 'D05228948AE03765468E89AB005EB101F0B9F5B47C8943644CAB4186578F810E' -and $manifest.package.sha256 -eq $srcPkgHash -and $manifest.version -eq 'V8') 'V8 package/manifest mismatch.'
$srcPayload=Join-Path $src '_package_payload';$srcAssets=Join-Path $src 'assets';$srcMeta=Join-Path $src 'metadata'
$srcPayloadMap=M $srcPayload;$roundBaseMap=M $baseRound;$srcAssetsMap=M $srcAssets;$srcMetaMap=M $srcMeta
Need ($srcPayloadMap.Count -eq 516 -and $roundBaseMap.Count -eq 516) 'V8 payload or roundtrip file count mismatch.'
$baseDiff=@($srcPayloadMap.Keys|Where-Object{-not $roundBaseMap.ContainsKey($_)-or $srcPayloadMap[$_]-ne $roundBaseMap[$_]})
Need ($baseDiff.Count -eq 0) 'V8 project payload differs from its verified roundtrip.'
$srcIntHash=HashFile (Join-Path $src $int);$srcExtHash=HashFile (Join-Path $src $ext)
$baseIntHash=HashFile (Join-Path $baseDec $int);$baseExtHash=HashFile (Join-Path $baseDec $ext)
Need ($srcIntHash -eq $manifest.preserved.engine_int_source_sha256 -and $baseIntHash -eq $manifest.preserved.engine_int_compiled_sha256) 'V8 INT reference hash mismatch.'
Need ($srcExtHash -eq $manifest.preserved.engine_ext_source_sha256 -and $baseExtHash -eq $manifest.preserved.engine_ext_compiled_sha256) 'V8 EXT reference hash mismatch.'
Write-Output "V8_INPUT=PASS PACKAGE=$srcPkgHash PAYLOAD=$($srcPayloadMap.Count) ASSETS=$($srcAssetsMap.Count) INT=$srcIntHash"

Write-Output 'CLONE V8 AND EDIT ONLY THE TWO SPATIALISER FIELDS'
New-Item -ItemType Directory -Path $dst|Out-Null
foreach($n in @('assets','metadata','_bank','_package_payload')){Copy-Item (Join-Path $src $n) -Destination $dst -Recurse}
Copy-Item (Join-Path $src 'master_bank.fspro') -Destination $dst
$txPath=Join-Path $dst $tx;$gearPath=Join-Path $dst $gear
$td=X $txPath;$gd=X $gearPath;$to=O $td;$go=O $gd
Need ((V $to[$txSpatial] 'extentMode') -eq '1' -and (V $go[$gearSpatial] 'extentMode') -eq '1') 'Expected V8 baseline extentMode=1 on both Spatialisers.'
Need (@($td.SelectNodes('/objects/object[@class="SpatialiserEffect"]')).Count -eq 1 -and @($gd.SelectNodes('/objects/object[@class="SpatialiserEffect"]')).Count -eq 1) 'Spatialiser inventory mismatch.'
S $to[$txSpatial] 'extentMode' '0';S $go[$gearSpatial] 'extentMode' '0'
SX $td $txPath;SX $gd $gearPath
Need ((V (O (X $txPath))[$txSpatial] 'extentMode') -eq '0' -and (V (O (X $gearPath))[$gearSpatial] 'extentMode') -eq '0') 'AUTO value did not persist.'
OnlyExtent (Join-Path $src $tx) $txPath $txSpatial
OnlyExtent (Join-Path $src $gear) $gearPath $gearSpatial
$dstAssetMap=M (Join-Path $dst 'assets');Need ($dstAssetMap.Count -eq $srcAssetsMap.Count) 'Asset count changed.'
$assetDiff=@($srcAssetsMap.Keys|Where-Object{-not $dstAssetMap.ContainsKey($_)-or $srcAssetsMap[$_]-ne $dstAssetMap[$_]})
Need ($assetDiff.Count -eq 0) 'Source assets changed.'
$dstMetaMap=M (Join-Path $dst 'metadata')
$metaDiff=@($srcMetaMap.Keys|Where-Object{-not $dstMetaMap.ContainsKey($_)-or $srcMetaMap[$_]-ne $dstMetaMap[$_]})
$wanted=@($tx.Substring(9),$gear.Substring(9))
Need ($metaDiff.Count -eq 2 -and @($metaDiff|Where-Object{$_ -notin $wanted}).Count -eq 0) "Unexpected source metadata changes: $($metaDiff -join ', ')"
Write-Output 'SOURCE_SCOPE=PASS changed=Transmission.extentMode, Gearbox.extentMode INT=V8_ORIGINAL TX_MAPPING=V8 GEARBOX=UNCONDITIONAL'

Write-Output 'BUILD FMOD BANK'
New-Item -ItemType Directory -Path $fmod|Out-Null
$had=Test-Path Env:ACECONV_BANK_VORBIS;$old=$env:ACECONV_BANK_VORBIS;$env:ACECONV_BANK_VORBIS='0.8'
try{& $ace fmodbank $dst $fmod *> (Join-Path $dst 'fmodbank_build.log');$fc=$LASTEXITCODE}finally{if($had){$env:ACECONV_BANK_VORBIS=$old}else{Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue}}
Need ($fc -eq 0) "aceconv fmodbank failed: $fc"
$built=Get-ChildItem $fmod -File -Recurse|Where-Object Name -eq 'master_bank_template.bank'|Select-Object -First 1
Need ($null -ne $built -and $built.Length -gt 0) 'master_bank_template.bank missing.'
$payload=Join-Path $dst '_package_payload';$payloadBank=Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank';$strings=Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
Copy-Item $built.FullName (Join-Path $dst '_bank\master_bank_template.bank') -Force
Copy-Item $built.FullName $payloadBank -Force
$stringsHash=HashFile $strings
Need ($stringsHash -eq $srcPayloadMap['content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank']) 'strings.bank changed.'
$payloadMap=M $payload;Need ($payloadMap.Count -eq 516) 'Payload file count changed.'
$payloadDiff=@($srcPayloadMap.Keys|Where-Object{-not $payloadMap.ContainsKey($_)-or $srcPayloadMap[$_]-ne $payloadMap[$_]})
Need ($payloadDiff.Count -eq 1 -and $payloadDiff[0] -eq 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank') "Unexpected payload differences: $($payloadDiff -join ', ')"
$payloadRows=@();foreach($f in Get-ChildItem $payload -File -Recurse|Sort-Object FullName){$r=$f.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\');$payloadRows+=[pscustomobject]@{file=$r;bytes=$f.Length;sha256=(HashFile $f.FullName)}}
$payloadRows|Export-Csv (Join-Path $dst 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8

Write-Output 'PACK PREVIEW AND CHECK-CAR'
$had=Test-Path Env:ACECONV_BANK_VORBIS;$old=$env:ACECONV_BANK_VORBIS;$env:ACECONV_BANK_VORBIS='0.8'
try{& $ace pack $payload $preview *> (Join-Path $dst 'pack.log');$pc=$LASTEXITCODE}finally{if($had){$env:ACECONV_BANK_VORBIS=$old}else{Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue}}
Need ($pc -eq 0 -and (Test-Path $preview)) "aceconv pack failed: $pc"
$pkgHash=HashFile $preview;$pkgBytes=(Get-Item $preview).Length
& $ace check-car $srcPkg *> (Join-Path $dst 'check-car_v8.txt');$v8Code=$LASTEXITCODE
& $ace check-car $preview *> (Join-Path $dst 'check-car_v8_2.txt');$v82Code=$LASTEXITCODE
$diag1=Diag (Join-Path $dst 'check-car_v8.txt');$diag2=Diag (Join-Path $dst 'check-car_v8_2.txt')
$diagDiff=@(Compare-Object $diag1 $diag2 -CaseSensitive)
if($diagDiff.Count -eq 0){'No diagnostic differences from V8.'|Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8}else{$diagDiff|Format-Table|Out-String|Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8}
Need ($v8Code -eq $v82Code -and $diagDiff.Count -eq 0) "check-car differs from V8: $v8Code/$v82Code diff=$($diagDiff.Count)"
$v8Errors=@($diag1|Where-Object{$_ -match '^ERROR\b'}).Count;$v8Warnings=@($diag1|Where-Object{$_ -match '^warn\b'}).Count
$v82Errors=@($diag2|Where-Object{$_ -match '^ERROR\b'}).Count;$v82Warnings=@($diag2|Where-Object{$_ -match '^warn\b'}).Count

Write-Output 'ACEconv FULL ROUNDTRIP'
& $ace unpack $preview $round *> (Join-Path $dst 'unpack.log')
Need ($LASTEXITCODE -eq 0) "aceconv unpack failed: $LASTEXITCODE"
$roundMap=M $round
$missing=@($payloadMap.Keys|Where-Object{-not $roundMap.ContainsKey($_)})
$extra=@($roundMap.Keys|Where-Object{-not $payloadMap.ContainsKey($_)})
$mismatch=@($payloadMap.Keys|Where-Object{$roundMap.ContainsKey($_)-and $payloadMap[$_]-ne $roundMap[$_]})
Need ($roundMap.Count -eq 516 -and $missing.Count -eq 0 -and $extra.Count -eq 0 -and $mismatch.Count -eq 0) "Roundtrip failure files=$($roundMap.Count) missing=$($missing.Count) extra=$($extra.Count) mismatch=$($mismatch.Count)"
[ordered]@{result='PASS';package=$preview;package_sha256=$pkgHash;files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;aceconv_bank_vorbis='0.8'}|ConvertTo-Json|Set-Content (Join-Path $dst 'roundtrip_report.json') -Encoding UTF8
Write-Output 'INDEPENDENT BANK-ONLY PACK AND DECOMPILE'
New-Item -ItemType Directory -Path (Join-Path $stage 'content\sfx') -Force|Out-Null
Copy-Item $payloadBank (Join-Path $stage 'content\sfx\master_bank.bank')
Copy-Item $strings (Join-Path $stage 'content\sfx\master_bank.strings.bank')
& $ace pack $stage $bankPkg *> (Join-Path $dst 'bank_only_pack.log')
Need ($LASTEXITCODE -eq 0) 'Bank-only pack failed.'
& $ace fmod-decompile $bankPkg 'master_bank' $dec *> (Join-Path $dst 'bank_decompile.log')
Need ($LASTEXITCODE -eq 0) 'Independent FMOD decompile failed.'
$cTx=Join-Path $dec $tx;$cGear=Join-Path $dec $gear;$cPreset=Join-Path $dec $preset;$cExt=Join-Path $dec $ext;$cInt=Join-Path $dec $int
foreach($p in @($cTx,$cGear,$cPreset,$cExt,$cInt)){Need (Test-Path $p) "Compiled metadata missing: $p"}

function CheckTx($ref,$test){
 $ro=O $ref;$to=O $test;$rids=CurveIds $ref;$tids=CurveIds $test
 Need ($rids.Count -eq 312 -and @(Compare-Object ($rids|Sort-Object) ($tids|Sort-Object)).Count -eq 0) 'TX curve ID count/set differs from V8.'
 $owners=@{};foreach($a in $ref.SelectNodes('/objects/object[@class="Automator"]')){foreach($id in (D $a 'automationCurves')){$owners[$id]=V $a 'nameOfPropertyBeingAutomated'}}
 $vol=0;$pitch=0;$points=0
 foreach($id in $rids){$a=$ro[$id];$b=$to[$id];$ap=D $a 'automationPoints';$bp=D $b 'automationPoints';Need ($ap.Count -eq $bp.Count) "TX points changed on $id";for($i=0;$i -lt $ap.Count;$i++){Need ((V $ro[$ap[$i]] 'position') -eq (V $to[$bp[$i]] 'position')) "TX X coordinate changed $id/$i";Need ((V $ro[$ap[$i]] 'value') -eq (V $to[$bp[$i]] 'value')) "TX Y value changed $id/$i";$points++};if($owners[$id] -eq 'volume'){$vol++}elseif($owners[$id] -eq 'pitch'){$pitch++}}
 Need ($vol -eq 162 -and $pitch -eq 150 -and $points -eq 27627) "TX V8 inventory mismatch: $vol/$pitch/$points"
 [pscustomobject]@{curves=$rids.Count;volume=$vol;pitch=$pitch;points=$points}
}
Write-Output 'VERIFY COMPILED TRANSMISSION'
$ctd=X $cTx;$cto=O $ctd;$cpo=O (X $cPreset);$gp=$cpo[$speed]
Need ((V $gp 'minimum') -eq '110' -and (V $gp 'maximum') -eq '410' -and (V $gp 'initialValue') -eq '150') 'V8 drivetrain_speed preset changed.'
$curveGate=CheckTx (X (Join-Path $src $tx)) $ctd
Need ((V $cto[$txMixer] 'volume') -eq '-0.3') 'Transmission MixerInput changed.'
$leaks=@();foreach($id in (D $cto[$leakCurve] 'automationPoints')){$p=$cto[$id];$leaks+=[pscustomobject]@{x=[double](V $p 'position');y=[double](V $p 'value')}}
$leaks=@($leaks|Sort-Object x)
Need ($leaks.Count -eq 2 -and $leaks[0].x -eq 110 -and $leaks[0].y -eq -80 -and $leaks[1].x -eq 125 -and $leaks[1].y -eq 0) 'V8 leak automation changed.'
$txSp=@($ctd.SelectNodes('/objects/object[@class="SpatialiserEffect"]'))
Need ($txSp.Count -eq 1 -and $txSp[0].GetAttribute('id') -eq $txSpatial -and (V $txSp[0] 'extentMode') -eq '0') 'Compiled TX Spatialiser is not AUTO.'
OnlyExtent (Join-Path $baseDec $tx) $cTx $txSpatial
Write-Output "TRANSMISSION=PASS V8_CURVES=$($curveGate.curves) POINTS=$($curveGate.points) SPATIALISER=AUTO"

Write-Output 'VERIFY COMPILED GEARBOX AND SHUFFLE BANK'
$verifier=Join-Path $work 'verify_v8_2_gearbox_bank.py'
$verifyText=Get-Content 'work\verify_v8_gearbox_bank.py' -Raw -Encoding UTF8
Need ([regex]::Matches($verifyText,'"extentMode": "1"').Count -eq 1) 'Original verifier extent value not found exactly once.'
$verifyText=$verifyText.Replace('"extentMode": "1"','"extentMode": "0"')
Set-Content $verifier $verifyText -Encoding UTF8
$gearLog=Join-Path $dst 'gearbox_bank_verification.json'
& python $verifier $payloadBank $cGear $up $down $upProxy $downProxy $speedProxy $gearSpatial *> $gearLog
Need ($LASTEXITCODE -eq 0) "Compiled Gearbox verification failed. See $gearLog"
$gearReport=Get-Content $gearLog -Raw -Encoding UTF8|ConvertFrom-Json
Need ($gearReport.result -eq 'PASS') 'Gearbox verifier result is not PASS.'
$cg=X $cGear;$cgs=@($cg.SelectNodes('/objects/object[@class="SpatialiserEffect"]'))
Need ($cgs.Count -eq 1 -and (V $cgs[0] 'extentMode') -eq '0') 'Compiled Gearbox Spatialiser is not AUTO.'
OnlyExtent (Join-Path $baseDec $gear) $cGear $gearSpatial
Write-Output 'GEARBOX=PASS UNCONDITIONAL SHUFFLE=2 MAX=1 WEIGHTS=25X4 GAIN=+3DB SPATIALISER=AUTO'

Write-Output 'VERIFY EXT/INT, COMPILED METADATA AND DECODED PCM'
$intHash=HashFile $cInt;$extHash=HashFile $cExt
Need ($intHash -eq $baseIntHash -and $extHash -eq $baseExtHash) 'Compiled EXT/INT differs from V8.'
$oldMeta=M (Join-Path $baseDec 'metadata');$newMeta=M (Join-Path $dec 'metadata')
$compiledDiff=@($oldMeta.Keys|Where-Object{-not $newMeta.ContainsKey($_)-or $oldMeta[$_]-ne $newMeta[$_]})
$extraMeta=@($newMeta.Keys|Where-Object{-not $oldMeta.ContainsKey($_)})
$expected=@($tx.Substring(9),$gear.Substring(9))
Need ($compiledDiff.Count -eq 2 -and $extraMeta.Count -eq 0 -and @($compiledDiff|Where-Object{$_ -notin $expected}).Count -eq 0) "Unexpected compiled metadata changes: $($compiledDiff -join ', ')"
$metaRows=@();foreach($k in $oldMeta.Keys|Sort-Object){$same=$oldMeta[$k]-eq $newMeta[$k];$metaRows+=[pscustomobject]@{file=$k;v8_sha256=$oldMeta[$k];v8_2_sha256=$newMeta[$k];result=$(if($same){'IDENTICAL'}else{'EXPECTED_EXTENTMODE_CHANGE'})}}
$metaRows|Export-Csv (Join-Path $dst 'compiled_metadata_diff.csv') -NoTypeInformation -Encoding UTF8
$oldPcm=M (Join-Path $baseDec 'assets\master_bank');$newPcm=M (Join-Path $dec 'assets\master_bank')
Need ($oldPcm.Count -eq $newPcm.Count) 'Decoded PCM file count changed.'
$pcmDiff=@();$pcmRows=@();foreach($k in $oldPcm.Keys|Sort-Object){Need $newPcm.ContainsKey($k) "PCM file missing: $k";$same=$oldPcm[$k]-eq $newPcm[$k];if(-not $same){$pcmDiff+=$k};$pcmRows+=[pscustomobject]@{file=$k;v8_sha256=$oldPcm[$k];v8_2_sha256=$newPcm[$k];result=$(if($same){'IDENTICAL'}else{'DIFFERENT'})}}
Need ($pcmDiff.Count -eq 0) "Decoded PCM differences: $($pcmDiff -join ', ')"
$pcmRows|Export-Csv (Join-Path $dst 'compiled_pcm_hashes.csv') -NoTypeInformation -Encoding UTF8
Write-Output "PRESERVATION=PASS EXT=$extHash INT=$intHash METADATA_DIFF=$($compiledDiff.Count) PCM=$($oldPcm.Count)/0"
Write-Output 'WRITE V8.2 MANIFEST AND REPORTS'
$bankHash=HashFile $payloadBank
$manifestOut=[ordered]@{
 version='V8.2';base_version='V8';source_v8_preview_sha256=$srcPkgHash;built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK');build_tool=$ace;aceconv_bank_vorbis='0.8'
 changes=[ordered]@{only=@('Transmission Spatialiser extentMode 1 -> 0 (AUTO)','Gearbox Spatialiser extentMode 1 -> 0 (AUTO)');other_source_metadata_changes=0}
 transmission=[ordered]@{mapping='V8 unchanged';preset_minimum=110;preset_maximum=410;initial_value=150;curves=$curveGate.curves;volume_curves=$curveGate.volume;pitch_curves=$curveGate.pitch;control_points=$curveGate.points;mixer_input_db=-0.3;leak='110:-80 dB to 125:0 dB';spatialiser='AUTO';compiled_gate='PASS'}
 gearbox=[ordered]@{mode='UNCONDITIONAL';conditions=0;trigger_conditions=0;speed_proxy_removed=$true;multisounds=2;sounds_each=4;shuffle_mode=2;max_playback_count=1;weights_per_sound=@(25,25,25,25);parent_volume_db=3;spatialiser='AUTO';compiled_gate='PASS'}
 preserved=[ordered]@{engine_ext_source_sha256=$srcExtHash;engine_int_source_sha256=$srcIntHash;engine_ext_compiled_sha256=$extHash;engine_int_compiled_sha256=$intHash;source_assets=$srcAssetsMap.Count;decoded_pcm_files=$oldPcm.Count;decoded_pcm_differences=0;int_unchanged='PASS'}
 payload=[ordered]@{files=$payloadMap.Count;changed_vs_v8=$payloadDiff;bank_sha256=$bankHash;strings_bank_sha256=$stringsHash;strings_bank_unchanged=$true}
 compiled_bank=[ordered]@{independent_decompile='PASS';transmission_v8_mapping='PASS';gearbox_unconditional='PASS';transmission_spatialiser='AUTO';gearbox_spatialiser='AUTO';ext_unchanged='PASS';int_unchanged='PASS';pcm='PASS';compiled_metadata_changes=$compiledDiff}
 check_car=[ordered]@{v8_exit=$v8Code;v8_2_exit=$v82Code;v8_errors=$v8Errors;v8_warnings=$v8Warnings;v8_2_errors=$v82Errors;v8_2_warnings=$v82Warnings;diagnostic_differences=$diagDiff.Count;result='PASS'}
 roundtrip=[ordered]@{files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;result='PASS'}
 package=[ordered]@{path=$preview;bytes=$pkgBytes;sha256=$pkgHash};installed=$false;runtime_auditioned=$false
}
$manifestOut|ConvertTo-Json -Depth 20|Set-Content (Join-Path $dst 'V8.2_manifest.json') -Encoding UTF8
$report=@(
'# Ferrari SF-25 Sound Edition V8.2 驗證報告','',
('日期：'+(Get-Date).ToString('yyyy-MM-dd')+'（Asia/Taipei）'),
'基底：V8 專案與 V8 Preview。',
'唯一修改：Transmission 與 Gearbox 的 SpatialiserEffect.extentMode 設為 AUTO（序列化值 0）。',
'',
'## Transmission','',
'保留 V8 mapping：drivetrain_speed 110..410、initial 150；312 條曲線（162 volume、150 pitch），27,627 個控制點。',
'Compiled Bank 反編譯後逐一核對曲線 ID、控制點數量與排列順序，以及每個控制點的 X 座標與 Y 值，與 V8 一致。',
'MixerInput -0.3 dB；Leak automation 110:-80 dB → 125:0 dB。',
'Transmission Spatialiser extentMode=0（AUTO）；其他 XML 內容與 V8 相同。',
'',
'## Gearbox','',
'保留 V8 的 UNCONDITIONAL 狀態：0 ParameterCondition、0 triggerConditions、drivetrain_speed proxy 已移除。',
'兩個 MultiSound 各 4 個聲音；Shuffle mode=2、max playback count=1、權重 25% × 4、父層增益 +3 dB。',
'Gearbox Spatialiser extentMode=0（AUTO）；其他 XML 內容與 V8 相同。',
'',
'## INT / EXT / 素材','',
('engine_int source SHA-256：'+$srcIntHash+'；與 V8 相同。'),
('engine_int compiled SHA-256：'+$intHash+'；與 V8 相同。'),
('engine_ext source SHA-256：'+$srcExtHash+'；與 V8 相同。'),
('engine_ext compiled SHA-256：'+$extHash+'；與 V8 相同。'),
('解碼 PCM：'+$oldPcm.Count+' 個檔案，SHA-256 差異 0。'),
'來源 assets 全部與 V8 相同；來源 metadata 只有 Transmission、Gearbox 兩個 Event 改變 extentMode。',
'',
'## 封裝驗證','',
('Preview：'+$preview),
('Package：'+$pkgBytes+' bytes；SHA-256：'+$pkgHash),
('aceconv roundtrip：'+$roundMap.Count+' 檔；missing 0、extra 0、SHA-256 mismatch 0。'),
("check-car：V8/V8.2 exit $v8Code/$v82Code；診斷差異 $($diagDiff.Count)；V8 $v8Errors errors / $v8Warnings warnings。"),
'獨立 Bank-only pack/decompile 通過；Transmission、Gearbox、Spatialiser、EXT、INT、PCM 均完成核對。',
'未安裝；未進行遊戲內播放或聽感測試。'
)
$report|Set-Content (Join-Path $dst 'V8.2_verified_report_zh-TW.md') -Encoding UTF8
$gate=@(
'# V8.2 Gate 表','',
'| 項目 | 規則 | 結果 | 判定 |',
'|---|---|---|---|',
'| 修改範圍 | 只改 TX / Gearbox extentMode | 2 個欄位 | PASS |',
('| Transmission | V8 mapping | '+$curveGate.curves+' 曲線 / '+$curveGate.points+' 點 | PASS |'),
'| Transmission Spatialiser | AUTO | compiled extentMode=0 | PASS |',
'| Gearbox | UNCONDITIONAL | 0 Condition / 0 triggerConditions | PASS |',
'| Gearbox Shuffle | mode 2 / max 1 / 25% × 4 | compiled Bank verified | PASS |',
'| Gearbox Spatialiser | AUTO | compiled extentMode=0 | PASS |',
'| INT | V8 原始內容 | source + compiled SHA-256 identical | PASS |',
'| EXT / PCM | V8 原始內容 | source + compiled SHA-256 / PCM identical | PASS |',
('| Roundtrip | 516 files | '+$roundMap.Count+' / missing 0 / extra 0 / hash mismatch 0 | PASS |'),
('| check-car | 與 V8 無診斷差異 | '+$diagDiff.Count+' differences | PASS |'),
'| 安裝 | 不安裝 | false | PASS |'
)
$gate|Set-Content (Join-Path $dst 'V8.2_gate_table_zh-TW.md') -Encoding UTF8
$buildLog=@(
'Ferrari SF-25 Sound Edition V8.2 Preview',
('V8 Preview SHA256: '+$srcPkgHash),
('Package: '+$preview),
('Bytes: '+$pkgBytes),
('SHA256: '+$pkgHash),
('Bank SHA256: '+$bankHash),
('Strings Bank SHA256: '+$stringsHash),
'Only source edits: TX Spatialiser extentMode 1->0; Gearbox Spatialiser extentMode 1->0.',
'Transmission V8 mapping unchanged: 312 curves / 27,627 points / preset 110..410 initial 150.',
'Gearbox unconditional: 0 conditions; Shuffle mode 2; max 1; 25 x 4; +3 dB.',
('INT source unchanged: '+$srcIntHash),
('INT compiled unchanged: '+$intHash),
('check-car: '+$v8Code+'/'+$v82Code+'; diff='+$diagDiff.Count),
('Roundtrip: '+$roundMap.Count+' files; missing 0; extra 0; hash mismatch 0.'),
('Decoded PCM unchanged: '+$oldPcm.Count),
'Installed=false','In-game audition=false'
)
$buildLog|Set-Content (Join-Path $dst 'build_log.txt') -Encoding UTF8

Write-Output 'ARCHIVE V8.2 AND VERIFY ALL FILE HASHES'
New-Item -ItemType Directory -Path $archive|Out-Null
$buildScript=Join-Path $work 'build_sf25_audiofix_v8_2.ps1';$verifier=Join-Path $work 'verify_v8_2_gearbox_bank.py'
$names=@((Split-Path -Leaf $preview),'master_bank.bank','master_bank.strings.bank','V8.2_manifest.json','V8.2_verified_report_zh-TW.md','V8.2_gate_table_zh-TW.md','build_log.txt','build_sf25_audiofix_v8_2.ps1','verify_v8_2_gearbox_bank.py','payload_file_hashes.csv','compiled_metadata_diff.csv','compiled_pcm_hashes.csv','check-car_v8.txt','check-car_v8_2.txt','check-car_diff.txt','roundtrip_report.json','gearbox_bank_verification.json','fmodbank_build.log','pack.log','unpack.log','bank_only_pack.log','bank_decompile.log')
foreach($n in $names){$from=if($n -eq (Split-Path -Leaf $preview)){$preview}elseif($n -eq 'master_bank.bank'){$payloadBank}elseif($n -eq 'master_bank.strings.bank'){$strings}elseif($n -eq 'build_sf25_audiofix_v8_2.ps1'){$buildScript}elseif($n -eq 'verify_v8_2_gearbox_bank.py'){$verifier}else{Join-Path $dst $n};Need (Test-Path $from) "Archive input missing: $from";Copy-Item $from $archive}
$rows=@();foreach($f in Get-ChildItem $archive -File|Sort-Object Name){$rows+=[pscustomobject]@{file=$f.Name;bytes=$f.Length;sha256=(HashFile $f.FullName)}}
[ordered]@{version='V8.2';base_version='V8';archive_path=$archive;source_v8_preview_sha256=$srcPkgHash;package_sha256=$pkgHash;files=$rows;installed=$false}|ConvertTo-Json -Depth 12|Set-Content (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$sums=@();foreach($f in Get-ChildItem $archive -File|Where-Object Name -ne 'SHA256SUMS.txt'|Sort-Object Name){$sums+=(HashFile $f.FullName)+'  '+$f.Name}
$sums|Set-Content (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII
$bad=@();foreach($line in Get-Content (Join-Path $archive 'SHA256SUMS.txt')){if($line -match '^([A-Fa-f0-9]{64})  (.+)$'){$want=$Matches[1].ToUpperInvariant();$p=Join-Path $archive $Matches[2];if(-not(Test-Path $p)-or(HashFile $p)-ne $want){$bad+=$Matches[2]}}else{$bad+='invalid line'}}
Need ($bad.Count -eq 0) "Archive checksum failures: $($bad -join ', ')"
Need ((HashFile $srcPkg) -eq $srcPkgHash) 'Original V8 Preview changed.'
$finalPayload=M $srcPayload;$finalMeta=M $srcMeta;$finalAssets=M $srcAssets
foreach($pair in @(@($srcPayloadMap,$finalPayload),@($srcMetaMap,$finalMeta),@($srcAssetsMap,$finalAssets))){$a=$pair[0];$b=$pair[1];Need ($a.Count -eq $b.Count) 'Original V8 source file count changed.';foreach($k in $a.Keys){Need ($b.ContainsKey($k)-and $a[$k]-eq $b[$k]) "Original V8 source changed: $k"}}
Write-Output '--- V8.2 BUILD VERIFIED ---'
Write-Output "TRANSMISSION=PASS V8_MAPPING CURVES=$($curveGate.curves) POINTS=$($curveGate.points) SPATIALISER=AUTO"
Write-Output 'GEARBOX=PASS UNCONDITIONAL SPATIALISER=AUTO'
Write-Output "INT=PASS SOURCE=$srcIntHash COMPILED=$intHash"
Write-Output "EXT=PASS SOURCE=$srcExtHash COMPILED=$extHash PCM=$($oldPcm.Count)/0"
Write-Output "CHECK_CAR=PASS EXIT=$v8Code/$v82Code DIFF=$($diagDiff.Count)"
Write-Output "ROUNDTRIP=PASS FILES=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"
Write-Output "PACKAGE=$preview BYTES=$pkgBytes SHA256=$pkgHash"
Write-Output "ARCHIVE=$archive FILES=$($rows.Count) SUMS=$($sums.Count) VERIFIED=PASS"
Write-Output "ARCHIVE_MANIFEST_SHA256=$(HashFile (Join-Path $archive 'archive_manifest.json'))"
Write-Output "SHA256SUMS_SHA256=$(HashFile (Join-Path $archive 'SHA256SUMS.txt'))"
Write-Output 'INSTALLED=FALSE'



