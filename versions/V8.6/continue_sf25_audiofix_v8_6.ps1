$ErrorActionPreference = 'Stop'
$w = (Get-Location).Path + '\work'
$src = Join-Path $w 'sf25_audiofix_v8_5_project'
$srcPkg = Join-Path $w 'SF25_Experience_audiofix_v8_5_preview.kspkg'
$srcDec = Join-Path $w 'v8_5_bank_decompiled'
$srcRound = Join-Path $w 'sf25_audiofix_v8_5_roundtrip'
$dst = Join-Path $w 'sf25_audiofix_v8_6_project'
$pkg = Join-Path $w 'SF25_Experience_audiofix_v8_6_preview.kspkg'
$dec = Join-Path $w 'v8_6_bank_decompiled'
$bankPkg = Join-Path $w 'v8_6_bank_only.kspkg'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$gearRel = 'metadata\Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$gearMeta = 'Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$gearId = '{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}'
$groupId = '{c1e797a9-e2c5-4b48-b550-9f1fc1563890}'
function Need([bool]$ok,[string]$msg){if(-not $ok){throw $msg}}
function Get-Sha256([string]$p){(Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash.ToUpperInvariant()}
function M([string]$r){$m=@{};foreach($f in Get-ChildItem -LiteralPath $r -File -Recurse){$k=$f.FullName.Substring($r.TrimEnd('\').Length).TrimStart('\');$m[$k]=Get-Sha256 $f.FullName};return $m}
function Get-FileDiff($a,$b){$keys=@($a.Keys+$b.Keys|Sort-Object -Unique);$out=@();foreach($k in $keys){if(!$a.ContainsKey($k)){$out += [pscustomobject]@{file=$k;status='ADDED';before='';after=$b[$k]}}elseif(!$b.ContainsKey($k)){$out += [pscustomobject]@{file=$k;status='REMOVED';before=$a[$k];after=''}}elseif($a[$k]-ne$b[$k]){$out += [pscustomobject]@{file=$k;status='CHANGED';before=$a[$k];after=$b[$k]}}};return $out}
function RX([string]$p){$d=New-Object System.Xml.XmlDocument;$d.PreserveWhitespace=$true;$d.Load((Resolve-Path -LiteralPath $p).Path);return $d}
function AssertGear([string]$p){$d=RX $p;$e=$d.SelectSingleNode('/objects/object[@class="Event"]');Need($null-ne$e-and$e.GetAttribute('id')-eq$gearId)'Independent Gearbox Event GUID mismatch.';Need($e.SelectSingleNode('property[@name="name"]/value').InnerText-ceq'gearbox')'Independent event name mismatch.';$g=@($d.SelectNodes('/objects/object[@class="EventMixerGroup"]'));Need($g.Count-eq1-and$g[0].GetAttribute('id')-eq$groupId)'Independent Gearbox EventMixerGroup mismatch.';Need($g[0].SelectSingleNode('property[@name="volume"]/value').InnerText-ceq'-80')'Independent Gearbox volume not -80.';return $d}
function AssertOnlyVolume([string]$a,[string]$b){$x=RX $a;$y=RX $b;$xo=@($x.SelectNodes('/objects/object'));$yo=@($y.SelectNodes('/objects/object'));Need($xo.Count-eq$yo.Count)'Independent Gearbox object count changed.';$map=@{};foreach($o in $xo){$map[$o.GetAttribute('id')]=$o};foreach($o in $yo){$id=$o.GetAttribute('id');Need($map.ContainsKey($id))("Unexpected Gearbox object $id");$old=$map[$id];if($id-eq$groupId){$old.SelectSingleNode('property[@name="volume"]/value').InnerText='__MASK__';$o.SelectSingleNode('property[@name="volume"]/value').InnerText='__MASK__'};Need($old.OuterXml-ceq$o.OuterXml)("Gearbox object changed beyond volume: $id");[void]$map.Remove($id)};Need($map.Count-eq0)'Independent Gearbox object removed.'}
Write-Output 'INDEPENDENT GEARBOX DECOMPILE CHECK'
$compiledGear=Join-Path $dec ('metadata\'+$gearMeta)
$baseCompiledGear=Join-Path $srcDec ('metadata\'+$gearMeta)
AssertGear $compiledGear|Out-Null
AssertOnlyVolume $baseCompiledGear $compiledGear
$oldMeta=M (Join-Path $srcDec 'metadata')
$newMeta=M (Join-Path $dec 'metadata')
$compiledDiff=Get-FileDiff $oldMeta $newMeta
$compiledChanged=@($compiledDiff|Where-Object status -eq 'CHANGED')
$compiledOther=@($compiledDiff|Where-Object status -ne 'CHANGED')
Need($compiledChanged.Count-eq1-and$compiledChanged[0].file-eq$gearMeta-and$compiledOther.Count-eq0)'Compiled metadata diff is not Gearbox-only.'
$compiledDiff|Export-Csv (Join-Path $dst 'compiled_metadata_diff.csv') -NoTypeInformation -Encoding UTF8
$oldPcm=M (Join-Path $srcDec 'assets\master_bank')
$newPcm=M (Join-Path $dec 'assets\master_bank')
$pcmDiff=Get-FileDiff $oldPcm $newPcm
Need($oldPcm.Count-eq687-and$newPcm.Count-eq687-and$pcmDiff.Count-eq0)'Decoded PCM hashes changed.'
$sourceMeta=M (Join-Path $src 'metadata')
$buildMeta=M (Join-Path $dst 'metadata')
$sourceDiff=Get-FileDiff $sourceMeta $buildMeta
$sourceChanged=@($sourceDiff|Where-Object status -eq 'CHANGED')
$sourceOther=@($sourceDiff|Where-Object status -ne 'CHANGED')
Need($sourceChanged.Count-eq1-and$sourceChanged[0].file-eq$gearMeta-and$sourceOther.Count-eq0)'Source metadata diff is not Gearbox-only.'
$assetBase=M (Join-Path $src 'assets')
$assetBuild=M (Join-Path $dst 'assets')
Need(@(Get-FileDiff $assetBase $assetBuild).Count-eq0)'Source assets changed.'
$payloadBase=M (Join-Path $src '_package_payload')
$payloadNew=M (Join-Path $dst '_package_payload')
$payloadDiff=Get-FileDiff $payloadBase $payloadNew
$payloadChanged=@($payloadDiff|Where-Object status -eq 'CHANGED')
$payloadOther=@($payloadDiff|Where-Object status -ne 'CHANGED')
Need($payloadNew.Count-eq516-and$payloadChanged.Count-eq1-and$payloadChanged[0].file-eq'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'-and$payloadOther.Count-eq0)'Payload changed outside master_bank.bank.'
$stringsRel='content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
$stringsHash=Get-Sha256 (Join-Path (Join-Path $dst '_package_payload') $stringsRel)
Need($stringsHash-eq$payloadBase[$stringsRel])'master_bank.strings.bank changed.'
$roundMap=M (Join-Path $w 'sf25_audiofix_v8_6_roundtrip')
Need($roundMap.Count-eq516-and@(Get-FileDiff $payloadNew $roundMap).Count-eq0)'Full package roundtrip mismatch.'
$check85=2;$check86=2
$check85Text=Get-Content (Join-Path $dst 'check-car_v8_5.txt')
$check86Text=Get-Content (Join-Path $dst 'check-car_v8_6.txt')
$d85=@($check85Text|Where-Object{$_-match'^\s*(ERROR|warn)\b'}|ForEach-Object{$_.Trim()}|Sort-Object)
$d86=@($check86Text|Where-Object{$_-match'^\s*(ERROR|warn)\b'}|ForEach-Object{$_.Trim()}|Sort-Object)
$diagDiff=@(Compare-Object $d85 $d86 -CaseSensitive)
Need($diagDiff.Count-eq0-and$d85.Count-eq$d86.Count)'check-car diagnostic comparison changed.'
$errors=@($d86|Where-Object{$_-match'^ERROR\b'}).Count
$warnings=@($d86|Where-Object{$_-match'^warn\b'}).Count
$pkgHash=Get-Sha256 $pkg;$pkgBytes=(Get-Item $pkg).Length
$bankHash=Get-Sha256 (Join-Path (Join-Path $dst '_package_payload') 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank')
$srcHash=Get-Sha256 $srcPkg;$srcBytes=(Get-Item $srcPkg).Length
Write-Output "DECOMPILE=PASS COMPILED_META_DIFF=$($compiledChanged.Count) PCM=$($oldPcm.Count)/0"
Write-Output "SOURCE_META_DIFF=$($sourceChanged.Count) ASSETS=$($assetBase.Count) IDENTICAL=TRUE"
Write-Output "PAYLOAD=$($payloadNew.Count) CHANGED=master_bank.bank STRINGS_IDENTICAL=TRUE"
Write-Output "ROUNDTRIP=$($roundMap.Count) HASH_MISMATCH=0"
Write-Output "CHECK_CAR_ERRORS=$errors WARNINGS=$warnings DIFF=$($diagDiff.Count)"
Write-Output "PACKAGE_BYTES=$pkgBytes PACKAGE_SHA256=$pkgHash BANK_SHA256=$bankHash"
$manifest=[ordered]@{
 version='V8.6';base_version='V8.5';built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
 source_preview_sha256=$srcHash;source_preview_bytes=$srcBytes;build_tool=$ace;aceconv_bank_vorbis='0.8'
 changes=[ordered]@{only='Gearbox EventMixerGroup volume';event_name='gearbox';event_guid=$gearId;event_mixer_group_id=$groupId;before_db=-6;after_db=-80;event_removed=$false}
 preserved=[ordered]@{source_assets=$assetBase.Count;source_metadata_changed_files=1;source_metadata_changed_path=$gearMeta;compiled_metadata_changed_files=1;compiled_metadata_changed_path=$gearMeta;decoded_pcm_files=$oldPcm.Count;decoded_pcm_hash_mismatches=0;gearbox_event_preserved=$true;other_events_unchanged=$true;strings_bank_sha256=$stringsHash;payload_files=$payloadNew.Count;payload_changed_file='content/cars/us_ferrari_sf_25/sfx/master_bank.bank'}
 check_car=[ordered]@{v8_5_exit=$check85;v8_6_exit=$check86;errors=$errors;warnings=$warnings;diagnostic_differences=$diagDiff.Count;result='PASS'}
 roundtrip=[ordered]@{files=$roundMap.Count;added=0;removed=0;sha256_mismatches=0;result='PASS'}
 decompile=[ordered]@{bank_only_pack_exit=0;fmod_decompile_exit=0;compiled_metadata_differences=1;decoded_pcm_files=$oldPcm.Count;pcm_hash_mismatches=0;gearbox_group_volume_db=-80;result='PASS'}
 package=[ordered]@{path=$pkg;bytes=$pkgBytes;sha256=$pkgHash;bank_sha256=$bankHash}
 installed=$false;runtime_auditioned=$false
}
$manifest|ConvertTo-Json -Depth 16|Set-Content (Join-Path $dst 'V8.6_manifest.json') -Encoding UTF8
$manifest|ConvertTo-Json -Depth 16|Set-Content (Join-Path $dst 'build_manifest.json') -Encoding UTF8
[ordered]@{version='V8.6';base_version='V8.5';scope='Gearbox EventMixerGroup volume only';event_guid=$gearId;event_mixer_group_id=$groupId;before_db=-6;after_db=-80;event_removed=$false;other_changes=@();installed=$false;runtime_auditioned=$false}|ConvertTo-Json -Depth 10|Set-Content (Join-Path $dst 'changes.json') -Encoding UTF8
@('# Ferrari SF-25 Sound Edition V8.6 Preview','',
'- Base: V8.5.',
'- Only edit: gearbox EventMixerGroup.volume from -6 dB to -80 dB.',
'- Gearbox Event GUID, parameters, GroupTrack and audio assets preserved. Event not removed.',
'- Source metadata and independently decompiled metadata each differ in Gearbox Event XML only.',
'- 688 source assets and 687 decoded PCM files are hash-identical to V8.5.',
'- The 516-file package payload differs only in master_bank.bank.',
'- aceconv build, package roundtrip, check-car comparison and independent FMOD decompile passed.',
'- Not installed; no in-game audition performed.')|Set-Content (Join-Path $dst 'README.md') -Encoding UTF8
@(
'# Ferrari SF-25 Sound Edition V8.6 Verification Report','',
('Date: '+(Get-Date).ToString('yyyy-MM-dd')),
('Base package SHA-256: '+$srcHash),
('Gearbox Event GUID: '+$gearId),
('EventMixerGroup GUID: '+$groupId),
'Volume: -6 dB -> -80 dB.',
'Event was preserved, not deleted.','',
('Source metadata changed files: '+$sourceChanged.Count+' (Gearbox only)'),
('Compiled metadata changed files: '+$compiledChanged.Count+' (Gearbox only)'),
('Source assets: '+$assetBase.Count+'; all identical.'),
('Decoded PCM: '+$oldPcm.Count+'; SHA-256 mismatches: 0.'),
('Package payload files: '+$payloadNew.Count+'; only master_bank.bank changed.'),
('Strings bank SHA-256 identical: '+$stringsHash),
('check-car exit: '+$check85+'/'+$check86+'; errors='+$errors+'; warnings='+$warnings+'; diagnostic diff='+$diagDiff.Count),
('Package roundtrip: '+$roundMap.Count+' files; added=0; removed=0; SHA-256 mismatch=0.'),
'Independent bank-only pack/decompile: PASS.',
('Preview: '+$pkg),
('Bytes: '+$pkgBytes),
('SHA-256: '+$pkgHash),
('Bank SHA-256: '+$bankHash),'',
'Not installed. Runtime audition is pending.'
)|Set-Content (Join-Path $dst 'V8.6_verified_report_en-US.md') -Encoding UTF8
Write-Output 'V8.6_INDEPENDENT_VERIFY_AND_MANIFEST=PASS'
