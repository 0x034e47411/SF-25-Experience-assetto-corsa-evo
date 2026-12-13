$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) { $PSNativeCommandUseErrorActionPreference = $false }

$work = Join-Path (Get-Location).Path 'work'
$src = Join-Path $work 'sf25_audiofix_v8_3_project'
$srcPkg = Join-Path $work 'SF25_Experience_audiofix_v8_3_preview.kspkg'
$srcRound = Join-Path $work 'sf25_audiofix_v8_3_roundtrip'
$srcDec = Join-Path $work 'v8_3_bank_decompiled'
$srcArchive = 'D:\SF-25 Experience\versions\V8.3'
$dst = Join-Path $work 'sf25_audiofix_v8_4_project'
$preview = Join-Path $work 'SF25_Experience_audiofix_v8_4_preview.kspkg'
$round = Join-Path $work 'sf25_audiofix_v8_4_roundtrip'
$dec = Join-Path $work 'v8_4_bank_decompiled'
$payload = Join-Path $dst '_package_payload'
$archive = 'D:\SF-25 Experience\versions\V8.4'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$tx = 'metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$txMeta = 'Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$preset = 'metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
$masterCurveId = '{e3cc5229-fa80-4ed6-8274-eae8f1d118a2}'
$masterId = '{aca3a575-47e8-4a95-916e-775fdcb19fe0}'
$expectedFade = @(
    [pscustomobject]@{x=70.0;y=-80.0}, [pscustomobject]@{x=110.0;y=-20.0},
    [pscustomobject]@{x=150.0;y=0.0}, [pscustomobject]@{x=300.0;y=0.0},
    [pscustomobject]@{x=330.0;y=-3.0}, [pscustomobject]@{x=360.0;y=-9.0},
    [pscustomobject]@{x=390.0;y=-18.0}, [pscustomobject]@{x=410.0;y=-30.0}
)

function Need([bool]$ok,[string]$message) { if (-not $ok) { throw $message } }
function Hash([string]$path) { (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant() }
function Map([string]$root) {
    Need (Test-Path -LiteralPath $root) "Map root missing: $root"
    $r=@{}
    foreach($f in Get-ChildItem -LiteralPath $root -File -Recurse){$rel=$f.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\');$r[$rel]=Hash $f.FullName}
    return ,$r
}
function ReadXml([string]$path) {$d=New-Object System.Xml.XmlDocument;$d.PreserveWhitespace=$true;$d.Load((Resolve-Path -LiteralPath $path));return $d}
function Objects($doc) {$r=@{};foreach($o in $doc.SelectNodes('/objects/object')){$r[$o.GetAttribute('id')]=$o};return ,$r}
function Val($o,[string]$n) {$x=$o.SelectSingleNode("property[@name='$n']/value");if($null -eq $x){throw "Missing property $n on $($o.GetAttribute('id'))"};return [string]$x.InnerText}
function Rel($o,[string]$n) {$x=$o.SelectSingleNode("relationship[@name='$n']");if($null -eq $x){return ,@()};$r=@();foreach($d in $x.SelectNodes('destination')){$r+=$d.InnerText.Trim()};return ,$r}
function Num([string]$s) {[double]::Parse($s,[Globalization.CultureInfo]::InvariantCulture)}
function Points($objMap,$curve) {$r=@();foreach($id in (Rel $curve 'automationPoints')){Need $objMap.ContainsKey($id) "Missing Master point $id";$o=$objMap[$id];$r+=[pscustomobject]@{id=$id;x=(Num (Val $o 'position'));y=(Num (Val $o 'value'))}};return ,$r}
function CompareMap($a,$b,[string]$label) {$missing=@($a.Keys|Where-Object{-not $b.ContainsKey($_)});$extra=@($b.Keys|Where-Object{-not $a.ContainsKey($_)});$diff=@($a.Keys|Where-Object{$b.ContainsKey($_)-and $a[$_] -ne $b[$_]});Need ($missing.Count -eq 0 -and $extra.Count -eq 0 -and $diff.Count -eq 0) "$label mismatch missing=$($missing.Count) extra=$($extra.Count) changed=$($diff.Count)"}
function PropertiesXml($o) {return (@($o.SelectNodes('property')|ForEach-Object{$_.OuterXml}) -join '')}
function RelationshipsXmlExcept($o,[string]$name) {return (@($o.SelectNodes('relationship')|Where-Object{$_.GetAttribute('name') -ne $name}|ForEach-Object{$_.OuterXml}) -join '')}

Write-Output 'V8.4 FINAL VERIFICATION'
foreach($path in @($src,$srcPkg,$srcRound,$srcDec,$dst,$preview,$round,$dec,$ace,(Join-Path $srcArchive 'SHA256SUMS.txt'))){Need (Test-Path -LiteralPath $path) "Required artifact missing: $path"}
Need (-not (Test-Path -LiteralPath $archive)) 'V8.4 archive already exists; refusing overwrite.'
$baseManifest=Get-Content (Join-Path $src 'V8.3_manifest.json') -Raw -Encoding UTF8|ConvertFrom-Json
$basePkgHash=Hash $srcPkg
Need ($baseManifest.version -eq 'V8.3' -and $baseManifest.package.sha256 -eq $basePkgHash) 'V8.3 manifest/package mismatch.'
Need ((Hash (Join-Path $srcArchive (Split-Path -Leaf $srcPkg))) -eq $basePkgHash) 'V8.3 archive package hash mismatch.'
$baseSums=0
foreach($line in Get-Content (Join-Path $srcArchive 'SHA256SUMS.txt') -Encoding ASCII){Need ($line -match '^([A-Fa-f0-9]{64})  (.+)$') 'Invalid V8.3 SHA256SUMS line.';$expected=$Matches[1].ToUpperInvariant();$file=Join-Path $srcArchive $Matches[2];Need (Test-Path $file) "V8.3 archive member missing: $($Matches[2])";Need ((Hash $file) -eq $expected) "V8.3 archived hash mismatch: $($Matches[2])";$baseSums++}
$srcPayload=Join-Path $src '_package_payload';$srcAssets=Join-Path $src 'assets';$srcMeta=Join-Path $src 'metadata'
$basePayloadMap=Map $srcPayload;$baseAssetMap=Map $srcAssets;$baseMetaMap=Map $srcMeta;$baseRoundMap=Map $srcRound
Need ($basePayloadMap.Count -eq 516 -and $baseRoundMap.Count -eq 516) 'V8.3 payload/roundtrip count mismatch.'
CompareMap $basePayloadMap $baseRoundMap 'V8.3 payload/roundtrip'
Need ($baseAssetMap.Count -eq 688) 'V8.3 assets file count mismatch.'

$dstAssets=Map (Join-Path $dst 'assets');CompareMap $baseAssetMap $dstAssets 'V8.3/V8.4 source assets'
$dstMeta=Map (Join-Path $dst 'metadata')
$srcMetaChanged=@($baseMetaMap.Keys|Where-Object{$dstMeta.ContainsKey($_)-and $baseMetaMap[$_] -ne $dstMeta[$_]})
$srcMetaMissing=@($baseMetaMap.Keys|Where-Object{-not $dstMeta.ContainsKey($_)})
$srcMetaExtra=@($dstMeta.Keys|Where-Object{-not $baseMetaMap.ContainsKey($_)})
Need ($srcMetaChanged.Count -eq 1 -and $srcMetaChanged[0] -eq $txMeta -and $srcMetaMissing.Count -eq 0 -and $srcMetaExtra.Count -eq 0) 'V8.4 source metadata changes exceed Transmission Event XML.'
$payloadMap=Map $payload
$payloadChanged=@($basePayloadMap.Keys|Where-Object{$payloadMap.ContainsKey($_)-and $basePayloadMap[$_] -ne $payloadMap[$_]})
$payloadMissing=@($basePayloadMap.Keys|Where-Object{-not $payloadMap.ContainsKey($_)})
$payloadExtra=@($payloadMap.Keys|Where-Object{-not $basePayloadMap.ContainsKey($_)})
Need ($payloadMap.Count -eq 516 -and $payloadChanged.Count -eq 1 -and $payloadChanged[0] -eq 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank' -and $payloadMissing.Count -eq 0 -and $payloadExtra.Count -eq 0) 'V8.4 package payload has unexpected changes.'
$stringsPath=Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
$baseStringsHash=$basePayloadMap['content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank']
Need ((Hash $stringsPath) -eq $baseStringsHash) 'V8.4 strings.bank differs from V8.3.'

$sourceTx=ReadXml (Join-Path $dst $tx);$sourceObj=Objects $sourceTx
$sourceMasterPoints=Points $sourceObj $sourceObj[$masterCurveId]
Need ($sourceMasterPoints.Count -eq 8) 'V8.4 source Master point count is not 8.'
for($i=0;$i -lt 8;$i++){Need ($sourceMasterPoints[$i].x -eq $expectedFade[$i].x -and $sourceMasterPoints[$i].y -eq $expectedFade[$i].y) "V8.4 source fade mismatch at index $i."}
$masterOwned=$false
foreach($aid in (Rel $sourceObj[$masterId] 'automators')){Need $sourceObj.ContainsKey($aid) "Missing Master automator $aid";$ao=$sourceObj[$aid];if((Val $ao 'nameOfPropertyBeingAutomated') -eq 'volume' -and ((Rel $ao 'automationCurves') -contains $masterCurveId)){$masterOwned=$true}}
Need $masterOwned 'Master volume curve attachment missing.'

$previewHash=Hash $preview;$previewBytes=(Get-Item -LiteralPath $preview).Length
$roundMap=Map $round
$roundMissing=@($payloadMap.Keys|Where-Object{-not $roundMap.ContainsKey($_)})
$roundExtra=@($roundMap.Keys|Where-Object{-not $payloadMap.ContainsKey($_)})
$roundMismatch=@($payloadMap.Keys|Where-Object{$roundMap.ContainsKey($_)-and $payloadMap[$_] -ne $roundMap[$_]})
Need ($roundMap.Count -eq 516 -and $roundMissing.Count -eq 0 -and $roundExtra.Count -eq 0 -and $roundMismatch.Count -eq 0) 'V8.4 aceconv package roundtrip failed.'
$roundReport=Get-Content (Join-Path $dst 'roundtrip_report.json') -Raw -Encoding UTF8|ConvertFrom-Json
Need ($roundReport.result -eq 'PASS' -and $roundReport.package_sha256 -eq $previewHash -and $roundReport.files -eq 516) 'V8.4 roundtrip report does not match current Preview.'

Write-Output 'CHECK-CAR REVALIDATION'
& $ace check-car $srcPkg *> (Join-Path $dst 'check-car_v8_3_finalverify.txt');$check83Exit=$LASTEXITCODE
& $ace check-car $preview *> (Join-Path $dst 'check-car_v8_4_finalverify.txt');$check84Exit=$LASTEXITCODE
$diag83=@(Get-Content (Join-Path $dst 'check-car_v8_3_finalverify.txt')|Where-Object{$_ -match '^\s*(ERROR|warn)\b'}|ForEach-Object{$_.Trim()}|Sort-Object)
$diag84=@(Get-Content (Join-Path $dst 'check-car_v8_4_finalverify.txt')|Where-Object{$_ -match '^\s*(ERROR|warn)\b'}|ForEach-Object{$_.Trim()}|Sort-Object)
$diagDiff=@(Compare-Object $diag83 $diag84 -CaseSensitive)
Need ($check83Exit -eq $check84Exit -and $diagDiff.Count -eq 0) "check-car V8.3/V8.4 mismatch exit=$check83Exit/$check84Exit diff=$($diagDiff.Count)."
$errors84=@($diag84|Where-Object{$_ -match '^ERROR\b'}).Count;$warnings84=@($diag84|Where-Object{$_ -match '^warn\b'}).Count
if($diagDiff.Count -eq 0){'No diagnostic differences from V8.3.'|Set-Content (Join-Path $dst 'check-car_diff.txt') -Encoding UTF8}

Write-Output 'INDEPENDENT FMOD DECOMPILE VALIDATION'
$compiledTx=ReadXml (Join-Path $dec $tx);$compiledObj=Objects $compiledTx
$compiledMasterPoints=Points $compiledObj $compiledObj[$masterCurveId]
Need ($compiledMasterPoints.Count -eq 8) 'Decompiled Master point count is not 8.'
for($i=0;$i -lt 8;$i++){Need ($compiledMasterPoints[$i].x -eq $expectedFade[$i].x -and $compiledMasterPoints[$i].y -eq $expectedFade[$i].y) "Decompiled Master fade mismatch at index $i."}
$baseCompiledTx=ReadXml (Join-Path $srcDec $tx);$baseCompiledObj=Objects $baseCompiledTx
$basePointIds=Rel $baseCompiledObj[$masterCurveId] 'automationPoints'
$compiledPointIds=Rel $compiledObj[$masterCurveId] 'automationPoints'
$baseIds=@($baseCompiledObj.Keys);$newIds=@($compiledObj.Keys)
$objMissing=@($baseIds|Where-Object{-not $compiledObj.ContainsKey($_)})
$objExtra=@($newIds|Where-Object{-not $baseCompiledObj.ContainsKey($_)})
Need ($objMissing.Count -eq 0 -and $objExtra.Count -eq 1 -and $compiledPointIds -contains $objExtra[0]) "Compiled Transmission object set mismatch missing=$($objMissing.Count) extra=$($objExtra -join ',')."
Need (@($basePointIds|Where-Object{$compiledPointIds -contains $_}).Count -eq 7) 'Compiled Master point pool does not preserve V8.3 point identities.'
Need ($compiledPointIds.Count -eq 8 -and @($compiledPointIds|Select-Object -Unique).Count -eq 8) 'Compiled Master points contain duplicate references.'
Need ($compiledObj[$objExtra[0]].GetAttribute('class') -eq 'AutomationPoint') 'New compiled object is not an AutomationPoint.'
Need ((Num (Val $compiledObj[$objExtra[0]] 'position')) -eq 410 -and (Num (Val $compiledObj[$objExtra[0]] 'value')) -eq -30) 'New compiled point is not the 410:-30 endpoint.'
Need ((PropertiesXml $baseCompiledObj[$masterCurveId]) -eq (PropertiesXml $compiledObj[$masterCurveId])) 'Compiled Master curve properties differ.'
Need ((RelationshipsXmlExcept $baseCompiledObj[$masterCurveId] 'automationPoints') -eq (RelationshipsXmlExcept $compiledObj[$masterCurveId] 'automationPoints')) 'Compiled Master non-point relationships differ.'
foreach($id in $baseIds){if($id -eq $masterCurveId -or $basePointIds -contains $id){continue};Need ($baseCompiledObj[$id].OuterXml -eq $compiledObj[$id].OuterXml) "Unrelated compiled Transmission object changed: $id"}
$oldMeta=Map (Join-Path $srcDec 'metadata');$newMeta=Map (Join-Path $dec 'metadata')
$compiledDiff=@($oldMeta.Keys|Where-Object{$newMeta.ContainsKey($_)-and $oldMeta[$_] -ne $newMeta[$_]})
$compiledMissing=@($oldMeta.Keys|Where-Object{-not $newMeta.ContainsKey($_)});$compiledExtra=@($newMeta.Keys|Where-Object{-not $oldMeta.ContainsKey($_)})
Need ($compiledDiff.Count -eq 1 -and $compiledDiff[0] -eq $txMeta -and $compiledMissing.Count -eq 0 -and $compiledExtra.Count -eq 0) 'Compiled metadata changes exceed Transmission Event XML.'
$oldPcm=Map (Join-Path $srcDec 'assets\master_bank');$newPcm=Map (Join-Path $dec 'assets\master_bank');CompareMap $oldPcm $newPcm 'V8.3/V8.4 decoded PCM'
$extRelative='metadata\Event\{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml';$intRelative='metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml'
Need ((Hash (Join-Path $srcDec $extRelative)) -eq (Hash (Join-Path $dec $extRelative))) 'Compiled EXT metadata changed.'
Need ((Hash (Join-Path $srcDec $intRelative)) -eq (Hash (Join-Path $dec $intRelative))) 'Compiled INT metadata changed.'
Need ((Hash (Join-Path $srcDec $preset)) -eq (Hash (Join-Path $dec $preset))) 'Compiled drivetrain_speed preset changed.'
$bankHash=Hash (Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank')
$bankPackLog=Get-Content (Join-Path $dst 'bank_only_pack.log') -Raw
$decompileLog=Get-Content (Join-Path $dst 'bank_decompile.log') -Raw
Need ($bankPackLog -match 'master_bank|\.kspkg|content') 'Bank-only pack log is empty or missing expected output.'
Need ($decompileLog -match '6 events') 'FMOD decompile log does not report expected event output.'

$metaRows=@();foreach($k in ($oldMeta.Keys|Sort-Object)){$metaRows += [pscustomobject]@{file=$k;v8_3_sha256=$oldMeta[$k];v8_4_sha256=$newMeta[$k];result=$(if($oldMeta[$k] -eq $newMeta[$k]){'IDENTICAL'}else{'EXPECTED_TX_CHANGE'})}}
$metaRows|Export-Csv (Join-Path $dst 'compiled_metadata_diff.csv') -NoTypeInformation -Encoding UTF8
$payloadRows=@();foreach($f in Get-ChildItem -LiteralPath $payload -File -Recurse|Sort-Object FullName){$rel=$f.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\');$payloadRows += [pscustomobject]@{file=$rel;bytes=$f.Length;sha256=(Hash $f.FullName)}}
$payloadRows|Export-Csv (Join-Path $dst 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8
$roundRows=@();foreach($k in ($roundMap.Keys|Sort-Object)){$roundRows += [pscustomobject]@{file=$k;payload_sha256=$payloadMap[$k];unpacked_sha256=$roundMap[$k];result='IDENTICAL'}}
$roundRows|Export-Csv (Join-Path $dst 'roundtrip_file_hashes.csv') -NoTypeInformation -Encoding UTF8
$roundRowsReport=[ordered]@{result='PASS';base_version='V8.3';package=$preview;package_sha256=$previewHash;files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;aceconv_vorbis='0.8'}
$roundRowsReport|ConvertTo-Json -Depth 8|Set-Content (Join-Path $dst 'roundtrip_report.json') -Encoding UTF8
Write-Output "VERIFY=PASS FADE_POINTS=8 TX_OBJECTS=$($compiledObj.Count) NEW_COMPILED_POINT=$($objExtra[0]) PCM=$($oldPcm.Count)/0"

$sourcePointIds=Rel $sourceObj[$masterCurveId] 'automationPoints'
$manifest=[ordered]@{
    version='V8.4';base_version='V8.3';built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
    source_preview_sha256=$basePkgHash;build_tool=$ace;aceconv_bank_vorbis='0.8'
    changes=[ordered]@{only='Transmission Event Master volume AutomationCurve';master_curve='70:-80,110:-20,150:0,300:0,330:-3,360:-9,390:-18,410:-30';removed_previous_gate='110:-80,125:0';preserved_high_fade='300:0,330:-3,360:-9,390:-18,410:-30';other_transmission_objects='identical to V8.3 compiled metadata except aceconv Master point GUID slot remap';parameter_preset='unchanged';gearbox_changed=$false;engine_ext_changed=$false;engine_int_changed=$false;assets_changed=$false;strings_bank_changed=$false}
    transmission=[ordered]@{master_curve_id=$masterCurveId;master_curve_points=8;master_curve_points_db=@($expectedFade|ForEach-Object{'{0}:{1}' -f $_.x,$_.y});source_added_point_id=$sourcePointIds[2];compiled_extra_point_id=$objExtra[0];runtime_units_verified=$false;runtime_auditioned=$false}
    preserved=[ordered]@{source_assets=$baseAssetMap.Count;decoded_pcm_files=$oldPcm.Count;decoded_pcm_hash_mismatches=0;gearbox_compiled_metadata_unchanged=$true;engine_ext_compiled_unchanged=$true;engine_int_compiled_unchanged=$true;strings_bank_sha256=$baseStringsHash;drivetrain_speed_preset_unchanged=$true}
    check_car=[ordered]@{v8_3_exit=$check83Exit;v8_4_exit=$check84Exit;v8_4_errors=$errors84;v8_4_warnings=$warnings84;diagnostic_differences=$diagDiff.Count;result='PASS'}
    roundtrip=[ordered]@{files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;result='PASS'}
    decompile=[ordered]@{bank_only_pack_exit=0;fmod_decompile_exit=0;compiled_metadata_differences=1;decoded_pcm_files=$oldPcm.Count;pcm_hash_mismatches=0;result='PASS'}
    package=[ordered]@{path=$preview;bytes=$previewBytes;sha256=$previewHash;bank_sha256=$bankHash};installed=$false
}
$manifest|ConvertTo-Json -Depth 20|Set-Content (Join-Path $dst 'V8.4_manifest.json') -Encoding UTF8
$report=@(
    '# Ferrari SF-25 Sound Edition V8.4 驗證報告','',('日期：'+(Get-Date).ToString('yyyy-MM-dd')+'（Asia/Taipei）'),
    '基底：V8.3 Preview、V8.3 專案及 V8.3 已解碼 FMOD Bank。','修改範圍：僅 Transmission Event 的 Master volume AutomationCurve。','',
    '## Transmission Master Fade','',
    '- V8.3 原始低端兩點 110:-80、125:0 已調整為 70:-80、110:-20，並新增 150:0。',
    '- V8.3 原有高端淡出完整保留：300:0、330:-3、360:-9、390:-18、410:-30 dB。',
    '- 最終八個控制點：70:-80、110:-20、150:0、300:0、330:-3、360:-9、390:-18、410:-30 dB。',
    '- 獨立反編譯後逐點核對數值、順序與數量；aceconv 會依序重用 Master AutomationPoint GUID，編譯後 GUID 與來源 XML 不必相同。',
    '- Master 曲線以外的 Transmission 物件均與 V8.3 編譯結果相同。','',
    '## 保留內容','',
    ('- Source metadata 僅 '+$txMeta+' 改變；Compiled metadata 僅同一份 Event XML 改變。'),
    ('- Source assets '+$baseAssetMap.Count+' 個檔案雜湊相同；解碼 PCM '+$oldPcm.Count+' 個檔案雜湊全部相同。'),
    '- EXT、INT、Gearbox 與 drivetrain_speed Preset metadata 保留。','- master_bank.strings.bank SHA-256 與 V8.3 相同。','',
    '## 建置與封裝驗證','',
    '- aceconv fmodbank、Preview pack、package unpack、Bank-only pack、FMOD decompile 均已完成。',
    ('- check-car V8.3/V8.4 exit：'+$check83Exit+'/'+$check84Exit+'；診斷差異 '+$diagDiff.Count+'；V8.4 '+$errors84+' errors / '+$warnings84+' warnings。'),
    ('- aceconv roundtrip：'+$roundMap.Count+' 個檔案，missing 0、extra 0、SHA-256 mismatch 0。'),
    '- 獨立 Bank-only decompile：Master 曲線八點通過；Compiled metadata 差異僅 Transmission Event。',
    ('- Preview：'+$preview),('- Package：'+$previewBytes+' bytes；SHA-256：'+$previewHash),('- master_bank.bank SHA-256：'+$bankHash),'',
    '## 尚待執行期驗證','',
    '- 尚未取得 SF-25 Profiler／Live Update capture；drivetrain_speed 實際單位及 runtime 映射仍未確認。',
    '- 尚未進行遊戲內 A/B 聽感測試。','- 本次未安裝、未執行遊戲內播放測試。'
)
$report|Set-Content (Join-Path $dst 'V8.4_verified_report_zh-TW.md') -Encoding UTF8
$gate=@(
    '# V8.4 Gate 表','', '| 項目 | 驗收條件 | 結果 | 判定 |','|---|---|---|---|',
    ('| 基底 | V8.3 Manifest / Preview SHA-256 相符 | '+$basePkgHash+' | PASS |'),
    '| Master 低端 | 70:-80、110:-20、150:0 | 反編譯後逐點相同 | PASS |',
    '| Master 高端 | 300:0、330:-3、360:-9、390:-18、410:-30 | 反編譯後逐點相同 | PASS |',
    '| 曲線結構 | 八點、順序正確、Master volume automator 保留 | PASS | PASS |',
    '| Transmission 其他物件 | 與 V8.3 decompile 相同 | 0 unexpected differences | PASS |',
    '| Source / compiled metadata | 僅 Transmission Event XML 改變 | 1 file each | PASS |',
    ('| Assets / PCM | Source assets '+$baseAssetMap.Count+' 個；Decoded PCM 無雜湊差異 | IDENTICAL | PASS |'),
    '| strings.bank / Preset | 與 V8.3 相同 | IDENTICAL | PASS |',
    ('| check-car | V8.3/V8.4 診斷集合一致 | '+$diagDiff.Count+' differences | PASS |'),
    ('| Roundtrip | 516 files、missing 0、extra 0、hash mismatch 0 | '+$roundMap.Count+'/0/0/0 | PASS |'),
    '| Decompile | Bank-only pack/decompile | Master fade verified | PASS |','| 安裝 | 不安裝 | false | PASS |','| Runtime 聽感 | 尚未執行遊戲內測試 | 待驗證 | PENDING |'
)
$gate|Set-Content (Join-Path $dst 'V8.4_gate_table_zh-TW.md') -Encoding UTF8
@('Ferrari SF-25 Sound Edition V8.4 Preview',('Base V8.3 SHA256: '+$basePkgHash),('Package: '+$preview),('Bytes: '+$previewBytes),('SHA256: '+$previewHash),('Bank SHA256: '+$bankHash),'Master fade: 70:-80,110:-20,150:0,300:0,330:-3,360:-9,390:-18,410:-30.',('Source metadata changes: '+$srcMetaChanged.Count+' (Transmission Event only)'),('Compiled metadata changes: '+$compiledDiff.Count+' (Transmission Event only)'),('Decoded PCM: '+$oldPcm.Count+' files; SHA-256 mismatches=0'),('check-car: '+$check83Exit+'/'+$check84Exit+'; diagnostic_diff='+$diagDiff.Count),('Roundtrip: '+$roundMap.Count+'; missing=0; extra=0; sha_mismatch=0'),'Installed=false','Runtime auditioned=false')|Set-Content (Join-Path $dst 'build_log.txt') -Encoding UTF8

Write-Output 'ARCHIVE V8.4'
New-Item -ItemType Directory -Path $archive|Out-Null
$archiveItems=@(
    @($preview,(Split-Path -Leaf $preview)),@((Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'),'master_bank.bank'),@($stringsPath,'master_bank.strings.bank'),
    @((Join-Path $dst 'V8.4_manifest.json'),'V8.4_manifest.json'),@((Join-Path $dst 'V8.4_verified_report_zh-TW.md'),'V8.4_verified_report_zh-TW.md'),@((Join-Path $dst 'V8.4_gate_table_zh-TW.md'),'V8.4_gate_table_zh-TW.md'),
    @((Join-Path $dst 'build_log.txt'),'build_log.txt'),@((Join-Path $work 'build_sf25_audiofix_v8_4.ps1'),'build_sf25_audiofix_v8_4.ps1'),@($PSCommandPath,'finalize_sf25_audiofix_v8_4.ps1'),
    @((Join-Path $dst 'payload_file_hashes.csv'),'payload_file_hashes.csv'),@((Join-Path $dst 'roundtrip_file_hashes.csv'),'roundtrip_file_hashes.csv'),@((Join-Path $dst 'compiled_metadata_diff.csv'),'compiled_metadata_diff.csv'),@((Join-Path $dst 'roundtrip_report.json'),'roundtrip_report.json'),
    @((Join-Path $dst 'check-car_v8_3_finalverify.txt'),'check-car_v8_3_finalverify.txt'),@((Join-Path $dst 'check-car_v8_4_finalverify.txt'),'check-car_v8_4_finalverify.txt'),@((Join-Path $dst 'check-car_diff.txt'),'check-car_diff.txt'),
    @((Join-Path $dst 'fmodbank_build.log'),'fmodbank_build.log'),@((Join-Path $dst 'pack.log'),'pack.log'),@((Join-Path $dst 'unpack.log'),'unpack.log'),@((Join-Path $dst 'bank_only_pack.log'),'bank_only_pack.log'),@((Join-Path $dst 'bank_decompile.log'),'bank_decompile.log')
)
foreach($item in $archiveItems){Need (Test-Path -LiteralPath $item[0]) "Archive source missing: $($item[0])";Copy-Item -LiteralPath $item[0] -Destination (Join-Path $archive $item[1])}
$archiveRows=@();foreach($f in Get-ChildItem -LiteralPath $archive -File|Sort-Object Name){$archiveRows += [pscustomobject]@{file=$f.Name;bytes=$f.Length;sha256=(Hash $f.FullName)}}
[ordered]@{version='V8.4';base='V8.3';archive=$archive;preview_sha256=$previewHash;files=$archiveRows;installed=$false}|ConvertTo-Json -Depth 12|Set-Content (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$sumLines=@();foreach($f in Get-ChildItem -LiteralPath $archive -File|Where-Object Name -ne 'SHA256SUMS.txt'|Sort-Object Name){$sumLines+=(Hash $f.FullName)+'  '+$f.Name};$sumLines|Set-Content (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII
$sumBad=@();foreach($line in Get-Content (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII){if($line -match '^([A-Fa-f0-9]{64})  (.+)$'){$expect=$Matches[1].ToUpperInvariant();$file=Join-Path $archive $Matches[2];if(!(Test-Path $file)-or(Hash $file)-ne $expect){$sumBad+=$Matches[2]}}else{$sumBad+='invalid line'}}
Need ($sumBad.Count -eq 0) "V8.4 archive SHA256 verification failed: $($sumBad -join ', ')"
Need ((Hash (Join-Path $archive (Split-Path -Leaf $preview))) -eq $previewHash) 'Archived V8.4 package hash mismatch.'

Write-Output 'VERIFY V8.3 BASELINE UNCHANGED'
Need ((Hash $srcPkg) -eq $basePkgHash) 'V8.3 preview changed.'
CompareMap $basePayloadMap (Map $srcPayload) 'V8.3 payload after V8.4 build'
CompareMap $baseAssetMap (Map $srcAssets) 'V8.3 assets after V8.4 build'
CompareMap $baseMetaMap (Map $srcMeta) 'V8.3 metadata after V8.4 build'
CompareMap $baseRoundMap (Map $srcRound) 'V8.3 roundtrip after V8.4 build'
Write-Output '--- V8.4 FINALIZATION COMPLETE ---'
Write-Output 'MASTER_FADE=PASS POINTS=70:-80,110:-20,150:0,300:0,330:-3,360:-9,390:-18,410:-30'
Write-Output "SOURCE_SCOPE=PASS METADATA_CHANGED=1 TX_ONLY ASSETS_IDENTICAL=TRUE"
Write-Output "COMPILED_SCOPE=PASS METADATA_DIFF=1 TX_ONLY PCM=$($oldPcm.Count)/0 EXT_INT_PRESET_IDENTICAL=TRUE"
Write-Output "CHECK_CAR=PASS EXIT=$check83Exit/$check84Exit DIFF=$($diagDiff.Count) ERRORS=$errors84 WARNINGS=$warnings84"
Write-Output "ROUNDTRIP=PASS FILES=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"
Write-Output "DECOMPILE=PASS MASTER_POINTS=8 TRANSMISSION_OTHER_OBJECTS=IDENTICAL"
Write-Output "PACKAGE=$preview BYTES=$previewBytes SHA256=$previewHash"
Write-Output "ARCHIVE=$archive FILES=$($archiveRows.Count) SUMS=$($sumLines.Count) VERIFIED=PASS"
Write-Output "ARCHIVE_MANIFEST_SHA256=$(Hash (Join-Path $archive 'archive_manifest.json'))"
Write-Output "SHA256SUMS_SHA256=$(Hash (Join-Path $archive 'SHA256SUMS.txt'))"
Write-Output 'INSTALLED=FALSE';Write-Output 'RUNTIME_AUDITIONED=FALSE'
