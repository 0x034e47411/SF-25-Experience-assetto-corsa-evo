$ErrorActionPreference = 'Stop'
$culture = [Globalization.CultureInfo]::InvariantCulture
$work = Join-Path (Get-Location) 'work'
$base = Join-Path $work 'sf25_audiofix_v7_4_project'
$basePreview = Join-Path $work 'SF25_Experience_audiofix_v7_4_preview.kspkg'
$target = Join-Path $work 'sf25_audiofix_v7_5_project'
$preview = Join-Path $work 'SF25_Experience_audiofix_v7_5_preview.kspkg'
$fmodOut = Join-Path $work 'sf25_audiofix_v7_5_fmodbank'
$roundtrip = Join-Path $work 'sf25_audiofix_v7_5_roundtrip'
$bankStage = Join-Path $work 'v7_5_bank_stage'
$bankOnly = Join-Path $work 'v7_5_bank_only.kspkg'
$decompile = Join-Path $work 'v7_5_bank_decompiled_project'
$archive = 'D:\SF-25 Experience\versions\V7.5'
$v74Decompile = Join-Path $work 'v7_4_bank_decompiled_project'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$verifier = Join-Path $work 'verify_v7_5_gearbox_bank.py'
$txRel = 'metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$presetRel = 'metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
$gearRel = 'metadata\Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$txParam = '{16d083f2-76f7-4605-b2eb-52bdd8f44b31}'
$txMixer = '{a274aa75-9c10-4674-9a36-767c27d86239}'
$txCurve = '{e3cc5229-fa80-4ed6-8274-eae8f1d118a2}'
$txPointA = '{27857baf-ec69-40de-ac0f-6b11053b265c}'
$txPointB = '{0601a83a-e4eb-4e94-877a-a21627b9a560}'
$gearEventId = '{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}'
$gearUp = '{2eb71a9c-a5e7-4c60-ac44-39b2ddb5d4d3}'
$gearDown = '{e1114a56-0671-439c-8db1-255def67f71b}'
$lgrl = '{b9b6c228-5f0e-4546-8154-87644dfc914e}'

function Sha([string]$p) { (Get-FileHash -LiteralPath $p -Algorithm SHA256).Hash }
function FileMap([string]$root) {
  $m=@{}
  foreach($f in Get-ChildItem -LiteralPath $root -File -Recurse) {
    $r=$f.FullName.Substring($root.TrimEnd('\').Length).TrimStart('\')
    $m[$r]=Sha $f.FullName
  }
  return ,$m
}
function Doc([string]$p) {
  $d=New-Object System.Xml.XmlDocument
  $d.PreserveWhitespace=$true
  $d.Load((Resolve-Path -LiteralPath $p))
  return $d
}
function SaveDoc([System.Xml.XmlDocument]$d,[string]$p) {
  $s=New-Object System.Xml.XmlWriterSettings
  $s.Encoding=New-Object System.Text.UTF8Encoding($false)
  $s.Indent=$false
  $s.NewLineHandling=[System.Xml.NewLineHandling]::None
  $w=[System.Xml.XmlWriter]::Create($p,$s)
  try { $d.Save($w) } finally { $w.Dispose() }
}
function ObjMap([System.Xml.XmlDocument]$d) {
  $m=@{}
  foreach($o in $d.SelectNodes('/objects/object')) { $m[[string]$o.GetAttribute('id')]=$o }
  return ,$m
}
function Val([System.Xml.XmlElement]$o,[string]$n) {
  $x=$o.SelectSingleNode("property[@name='$n']/value")
  if($null -eq $x) { throw "Missing property $n on $($o.GetAttribute('id'))" }
  return [string]$x.InnerText
}
function SetVal([System.Xml.XmlElement]$o,[string]$n,[string]$v) {
  $x=$o.SelectSingleNode("property[@name='$n']/value")
  if($null -eq $x) { throw "Missing property $n on $($o.GetAttribute('id'))" }
  $x.InnerText=$v
}
function Rows([System.Xml.XmlElement]$c,[hashtable]$m) {
  $r=@()
  foreach($d in $c.SelectNodes("relationship[@name='automationPoints']/destination")) {
    $id=[string]$d.InnerText;$p=$m[$id]
    if($null -eq $p) { throw "Missing automation point $id" }
    $r+=,[pscustomobject]@{Id=$id;X=[double]::Parse((Val $p 'position'),$culture);Y=[double]::Parse((Val $p 'value'),$culture)}
  }
  return @($r | Sort-Object X)
}
function Eval([object[]]$r,[double]$x) {
  $a=@($r | Sort-Object X)
  foreach($p in $a) { if([Math]::Abs($p.X-$x)-lt 0.000001) { return [double]$p.Y } }
  if($x -le $a[0].X) { return [double]$a[0].Y }
  if($x -ge $a[-1].X) { return [double]$a[-1].Y }
  for($i=0;$i -lt $a.Count-1;$i++) {
    if($a[$i].X -lt $x -and $a[$i+1].X -gt $x) {
      $t=($x-$a[$i].X)/($a[$i+1].X-$a[$i].X)
      return ($a[$i].Y+(($a[$i+1].Y-$a[$i].Y)*$t))
    }
  }
  throw "Interpolation failed at $x"
}
function AssertSource([string]$root,[hashtable]$snap) {
  $bad=@()
  foreach($r in $snap.Keys) {
    $p=Join-Path $root $r
    if(-not(Test-Path -LiteralPath $p)) { $bad+="missing:$r";continue }
    $f=Get-Item -LiteralPath $p;$s=$snap[$r]
    if($f.Length -ne $s.bytes -or $f.LastWriteTimeUtc.Ticks -ne $s.ticks -or (Sha $p) -ne $s.sha) { $bad+="changed:$r" }
  }
  if($bad.Count) { throw "V7.4 source changed: $($bad -join ',')" }
  return 0
}
foreach($p in @($base,$basePreview,$ace,$v74Decompile,$verifier)) { if(-not(Test-Path -LiteralPath $p)) { throw "Missing required input: $p" } }
foreach($p in @($target,$preview,$fmodOut,$roundtrip,$bankStage,$bankOnly,$decompile,$archive)) {
  if(Test-Path -LiteralPath $p) { throw "Refusing to overwrite existing output: $p" }
}
$baseManifest=Get-Content (Join-Path $base 'V7.4_manifest.json') -Raw | ConvertFrom-Json
$basePreviewHash=Sha $basePreview
if($baseManifest.version -ne 'V7.4' -or $baseManifest.package.sha256 -ne $basePreviewHash -or $baseManifest.installed -ne $false) {
  throw 'V7.4 preview / manifest identity mismatch or unexpected install state.'
}
$payloadBase=Join-Path $base '_package_payload'
$basePayloadMap=FileMap $payloadBase
if($basePayloadMap.Count -ne 516) { throw "V7.4 payload count unexpected: $($basePayloadMap.Count)" }
$stringsPath=Join-Path $payloadBase 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
$stringsHash=Sha $stringsPath

Write-Output 'SNAPSHOT V7.4 source project.'
$sourceSnap=@{}
foreach($f in Get-ChildItem -LiteralPath $base -File -Recurse) {
  $r=$f.FullName.Substring($base.TrimEnd('\').Length).TrimStart('\')
  $sourceSnap[$r]=[pscustomobject]@{bytes=$f.Length;ticks=$f.LastWriteTimeUtc.Ticks;sha=(Sha $f.FullName)}
}
if($sourceSnap.Count -lt 2000) { throw 'Unexpected small V7.4 source project.' }
Write-Output "V7_4_SOURCE_FILES=$($sourceSnap.Count)"
New-Item -ItemType Directory -Path $target | Out-Null
Get-ChildItem -LiteralPath $base -Force | ForEach-Object { Copy-Item -LiteralPath $_.FullName -Destination $target -Recurse -Force }
$copied=FileMap $target
if($copied.Count -ne $sourceSnap.Count) { throw 'V7.4 clone file count mismatch.' }
foreach($r in $sourceSnap.Keys) { if($copied[$r] -ne $sourceSnap[$r].sha) { throw "V7.4 clone hash mismatch: $r" } }

Write-Output 'TRANSMISSION edits.'
$txPath=Join-Path $target $txRel
$tx=Doc $txPath
$txMap=ObjMap $tx
$presetPath=Join-Path $target $presetRel
$preset=Doc $presetPath
$presetMap=ObjMap $preset
$gp=$presetMap[$txParam]
if($null -eq $gp -or [double](Val $gp 'minimum') -ne 60 -or [double](Val $gp 'maximum') -ne 360 -or [double](Val $gp 'initialValue') -ne 150) {
  throw 'Unexpected V7.4 drivetrain_speed range / initial value.'
}
SetVal $gp 'minimum' '110';SetVal $gp 'maximum' '410'
SaveDoc $preset $presetPath
$txMixObj=$txMap[$txMixer]
if($null -eq $txMixObj -or [Math]::Abs([double](Val $txMixObj 'volume')) -gt 0.000001) { throw 'Transmission MixerInput is not 0 dB.' }

$speedCurves=@()
$curveBefore=@{}
foreach($c in $tx.SelectNodes('/objects/object[@class="AutomationCurve"]')) {
  $pr=$c.SelectSingleNode("relationship[@name='parameter']/destination")
  if($null -ne $pr -and $pr.InnerText -eq $txParam -and $c.GetAttribute('id') -ne $txCurve) {
    $speedCurves+=,$c
    $curveBefore[[string]$c.GetAttribute('id')]=$c.OuterXml
  }
}
if($speedCurves.Count -ne 311) { throw "Expected 311 drivetrain_speed curves, got $($speedCurves.Count)" }
$fade=$txMap[$txCurve]
if($null -eq $fade) { throw 'Transmission master volume automation curve missing.' }
$fadeRows=Rows $fade $txMap
if($fadeRows.Count -ne 2 -or $fadeRows[0].X -ne 60 -or $fadeRows[0].Y -ne -80 -or $fadeRows[1].X -ne 75 -or $fadeRows[1].Y -ne 0) {
  throw 'Unexpected V7.4 transmission fade points.'
}
SetVal $txMap[$txPointA] 'position' '110'
SetVal $txMap[$txPointB] 'position' '125'
SaveDoc $tx $txPath
$txCheck=Doc $txPath;$txCheckMap=ObjMap $txCheck
$fadeRows=Rows $txCheckMap[$txCurve] $txCheckMap
if($fadeRows.Count -ne 2 -or $fadeRows[0].X -ne 110 -or $fadeRows[0].Y -ne -80 -or $fadeRows[1].X -ne 125 -or $fadeRows[1].Y -ne 0) {
  throw 'Transmission fade check failed.'
}
foreach($id in $curveBefore.Keys) {
  $now=$txCheckMap[$id].OuterXml
  if($now -cne $curveBefore[$id]) { throw "Existing drivetrain_speed curve coordinates changed: $id" }
}
$fadeGate=@()
foreach($v in @(110,112.5,115,117.5,120,122.5,125,150,410)) {
  $actual=Eval $fadeRows $v
  $expected=if($v -le 110){-80.0}elseif($v -ge 125){0.0}else{-80.0+(($v-110.0)/15.0*80.0)}
  if([Math]::Abs($actual-$expected) -gt 0.000001) { throw "Transmission fade interpolation mismatch at $v" }
  $fadeGate+=,[pscustomobject]@{drivetrain_speed=$v;volume_db=[Math]::Round($actual,6);result='PASS'}
}
$fadeGate | Export-Csv (Join-Path $target 'transmission_v7_5_gate.csv') -NoTypeInformation -Encoding UTF8
Write-Output "TRANSMISSION_STATIC_PASS RANGE=110..410 CURVES=$($speedCurves.Count) COORDS=UNCHANGED MIXERINPUT=0 FADE=110:-80/125:0"

Write-Output 'GEARBOX edits: remove Lgrl conditions and proxy.'
$gearPath=Join-Path $target $gearRel
$gear=Doc $gearPath
$gearMap=ObjMap $gear
$gearEvent=$gearMap[$gearEventId]
if($null -eq $gearEvent) { throw 'Gearbox Event object missing.' }
$proxies=@()
foreach($proxy in $gear.SelectNodes('/objects/object[@class="ParameterProxy"]')) {
  $r=$proxy.SelectSingleNode("relationship[@name='preset']/destination")
  if($null -ne $r -and $r.InnerText -eq $lgrl) { $proxies+=,$proxy }
}
if($proxies.Count -ne 1) { throw "Expected one Lgrl ParameterProxy, found $($proxies.Count)" }
$proxyId=[string]$proxies[0].GetAttribute('id')
$params=$gearEvent.SelectSingleNode("relationship[@name='parameters']")
if($null -eq $params) { throw 'Gearbox Event parameters relationship missing.' }
$proxyLinks=@($params.SelectNodes('destination') | Where-Object { $_.InnerText -eq $proxyId })
if($proxyLinks.Count -ne 1) { throw 'Lgrl ParameterProxy not linked exactly once.' }
$conditionIds=@()
foreach($parentId in @($gearUp,$gearDown)) {
  $parent=$gearMap[$parentId]
  if($null -eq $parent -or $parent.GetAttribute('class') -ne 'MultiSound') { throw "Gearbox MultiSound missing: $parentId" }
  if([Math]::Abs([double](Val $parent 'volume')-3) -gt 0.000001) { throw "Gearbox parent gain is not +3 dB: $parentId" }
  if(@($parent.SelectNodes("relationship[@name='sounds']/destination")).Count -ne 4) { throw "Gearbox sound list changed: $parentId" }
  $rel=$parent.SelectSingleNode("relationship[@name='triggerConditions']")
  if($null -eq $rel) { throw "Lgrl trigger condition relationship missing: $parentId" }
  $ids=@($rel.SelectNodes('destination') | ForEach-Object { [string]$_.InnerText })
  if($ids.Count -ne 1) { throw "Unexpected trigger condition count: $parentId" }
  $conditionIds+=,$ids[0]
}
if(@($conditionIds | Sort-Object -Unique).Count -ne 2) { throw 'Two unique ParameterCondition objects expected.' }
foreach($id in $conditionIds) {
  $o=$gearMap[$id]
  if($null -eq $o -or $o.GetAttribute('class') -ne 'ParameterCondition') { throw "ParameterCondition missing: $id" }
  $p=$o.SelectSingleNode("relationship[@name='parameter']/destination")
  if($null -eq $p -or $p.InnerText -ne $lgrl) { throw "Condition does not target Lgrl: $id" }
}
$params.RemoveChild($proxyLinks[0]) | Out-Null
foreach($id in @($gearUp,$gearDown)) {
  $rel=$gearMap[$id].SelectSingleNode("relationship[@name='triggerConditions']")
  $gearMap[$id].RemoveChild($rel) | Out-Null
}
foreach($id in @($proxyId)+$conditionIds) {
  $o=$gearMap[$id]
  if($null -eq $o) { throw "Lgrl object missing: $id" }
  $o.ParentNode.RemoveChild($o) | Out-Null
}
SaveDoc $gear $gearPath
$gearCheck=Doc $gearPath
foreach($id in @($gearUp,$gearDown)) {
  $o=$gearCheck.SelectSingleNode("/objects/object[@id='$id']")
  if($null -ne $o.SelectSingleNode("relationship[@name='triggerConditions']")) { throw "triggerConditions remain on $id" }
  if([Math]::Abs([double](Val $o 'volume')-3) -gt 0.000001) { throw "Parent gain changed: $id" }
  if(@($o.SelectNodes("relationship[@name='sounds']/destination")).Count -ne 4) { throw "Sound list changed: $id" }
}
if($null -ne $gearCheck.SelectSingleNode("/objects/object[@id='$proxyId']")) { throw 'Lgrl ParameterProxy still exists.' }
if(@($gearCheck.SelectNodes('/objects/object[@class="ParameterCondition"]')).Count -ne 0) { throw 'ParameterCondition objects remain in gearbox event.' }
$remainParams=@($gearCheck.SelectNodes("/objects/object[@class='Event']/relationship[@name='parameters']/destination"))
if($remainParams.Count -ne 2) { throw "Expected two gear parameter proxies to remain, got $($remainParams.Count)" }
Write-Output 'GEARBOX_STATIC_PASS LGRL_CONDITIONS=REMOVED MULTISOUNDS=2 SHUFFLE_INHERITED PARENT=+3dB'

Write-Output 'STATIC SCOPE: only the requested three metadata files may change.'
$metaBase=FileMap (Join-Path $base 'metadata')
$metaNew=FileMap (Join-Path $target 'metadata')
$metaDiff=@()
foreach($r in $metaBase.Keys) {
  if(-not $metaNew.ContainsKey($r)) { throw "Metadata file missing from V7.5: $r" }
  if($metaBase[$r] -ne $metaNew[$r]) { $metaDiff+=,$r }
}
foreach($r in $metaNew.Keys) { if(-not $metaBase.ContainsKey($r)) { throw "Unexpected metadata file: $r" } }
$expectedMeta=@(
  'Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml',
  'ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml',
  'Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
) | Sort-Object
$metaDiff=@($metaDiff | Sort-Object)
if(@(Compare-Object $metaDiff $expectedMeta).Count -ne 0) { throw "Unexpected metadata diff: $($metaDiff -join ',')" }
$assetBase=FileMap (Join-Path $base 'assets')
$assetNew=FileMap (Join-Path $target 'assets')
if($assetBase.Count -ne $assetNew.Count) { throw 'Source audio asset count changed.' }
foreach($r in $assetBase.Keys) {
  if(-not $assetNew.ContainsKey($r) -or $assetBase[$r] -ne $assetNew[$r]) { throw "Source audio asset changed: $r" }
}
$metaDiff | ForEach-Object {
  [pscustomobject]@{file=$_;v7_4_sha256=$metaBase[$_];v7_5_sha256=$metaNew[$_];result='EXPECTED'}
} | Export-Csv (Join-Path $target 'event_scope_hashes.csv') -NoTypeInformation -Encoding UTF8

Write-Output 'FMOD BUILD: aceconv Vorbis quality 0.8.'
$fmodLog=Join-Path $target 'fmodbank_build.log'
New-Item -ItemType Directory -Path $fmodOut | Out-Null
$hadVorbis=Test-Path Env:ACECONV_BANK_VORBIS
$oldVorbis=$env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS='0.8'
try { & $ace fmodbank $target $fmodOut *> $fmodLog; $fmodCode=$LASTEXITCODE }
finally {
  if($hadVorbis) { $env:ACECONV_BANK_VORBIS=$oldVorbis }
  else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
if($fmodCode -ne 0) { Get-Content $fmodLog -Tail 100; throw "aceconv fmodbank failed: $fmodCode" }
$builtBank=Get-ChildItem -LiteralPath $fmodOut -File -Recurse | Where-Object Name -eq 'master_bank_template.bank' | Select-Object -First 1
if($null -eq $builtBank -or $builtBank.Length -le 0) { throw 'Compiled master_bank_template.bank missing.' }
$payload=Join-Path $target '_package_payload'
$payloadBank=Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
Copy-Item -LiteralPath $builtBank.FullName -Destination (Join-Path $target '_bank\master_bank_template.bank') -Force
Copy-Item -LiteralPath $builtBank.FullName -Destination $payloadBank -Force
$stringsPath=Join-Path $payload 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
if((Sha $stringsPath) -ne $stringsHash) { throw 'V7.4 strings bank changed unexpectedly.' }
$payloadMap=FileMap $payload
if($payloadMap.Count -ne 516) { throw "Payload file count changed: $($payloadMap.Count)" }
$payloadDiff=@()
foreach($r in $basePayloadMap.Keys) {
  if(-not $payloadMap.ContainsKey($r)) { throw "Payload file missing: $r" }
  if($basePayloadMap[$r] -ne $payloadMap[$r]) {
    if($r -ne 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank') { throw "Unexpected payload modification: $r" }
    $payloadDiff+=,$r
  }
}
if($payloadDiff.Count -ne 1) { throw "Expected only master_bank.bank payload diff, found $($payloadDiff.Count)" }
$payloadHashes=@()
foreach($f in Get-ChildItem -LiteralPath $payload -File -Recurse | Sort-Object FullName) {
  $r=$f.FullName.Substring($payload.TrimEnd('\').Length).TrimStart('\')
  $payloadHashes+=,[pscustomobject]@{file=$r;bytes=$f.Length;sha256=(Sha $f.FullName)}
}
$payloadHashes | Export-Csv (Join-Path $target 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8

Write-Output 'PACKAGE: preview pack and baseline check-car comparison.'
$packLog=Join-Path $target 'pack.log'
$hadVorbis=Test-Path Env:ACECONV_BANK_VORBIS
$oldVorbis=$env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS='0.8'
try { & $ace pack $payload $preview *> $packLog; $packCode=$LASTEXITCODE }
finally {
  if($hadVorbis) { $env:ACECONV_BANK_VORBIS=$oldVorbis }
  else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
if($packCode -ne 0) { Get-Content $packLog -Tail 80; throw "aceconv pack failed: $packCode" }
if(-not(Test-Path -LiteralPath $preview) -or (Get-Item $preview).Length -le 0) { throw 'V7.5 preview missing or empty.' }
$baseCheck=Join-Path $target 'check-car_baseline_v7_4.txt'
$newCheck=Join-Path $target 'check-car_v7_5.txt'
& $ace check-car $basePreview *> $baseCheck
$baseCheckCode=$LASTEXITCODE
& $ace check-car $preview *> $newCheck
$newCheckCode=$LASTEXITCODE
function Diagnostics([string]$p) {
  @(Get-Content -LiteralPath $p | Where-Object { $_ -match '^\s*(ERROR|warn)\b' } | ForEach-Object { $_.Trim() } | Sort-Object)
}
$baseDiag=Diagnostics $baseCheck
$newDiag=Diagnostics $newCheck
$baseErrors=@($baseDiag | Where-Object { $_ -match '^ERROR\b' }).Count
$baseWarnings=@($baseDiag | Where-Object { $_ -match '^warn\b' }).Count
$newErrors=@($newDiag | Where-Object { $_ -match '^ERROR\b' }).Count
$newWarnings=@($newDiag | Where-Object { $_ -match '^warn\b' }).Count
$diagDiff=@(Compare-Object $baseDiag $newDiag -CaseSensitive)
if($baseErrors -ne 32 -or $baseWarnings -ne 5) { throw "V7.4 check-car baseline not 32/5: $baseErrors/$baseWarnings" }
if($newErrors -ne 32 -or $newWarnings -ne 5 -or $diagDiff.Count -ne 0 -or $baseCheckCode -ne $newCheckCode) {
  throw "V7.5 check-car mismatch: baseline $baseErrors/$baseWarnings ($baseCheckCode); V7.5 $newErrors/$newWarnings ($newCheckCode); diff=$($diagDiff.Count)"
}

$diagDiff | Format-Table -AutoSize | Out-String | Set-Content (Join-Path $target 'check-car_diff.txt') -Encoding UTF8
if($diagDiff.Count -eq 0) { 'No diagnostic differences from V7.4.' | Set-Content (Join-Path $target 'check-car_diff.txt') -Encoding UTF8 }
Write-Output "CHECK_CAR_PASS BASELINE=$baseErrors/$baseWarnings V7_5=$newErrors/$newWarnings DIFF=$($diagDiff.Count) EXIT=$baseCheckCode/$newCheckCode"

Write-Output 'ROUNDTRIP: unpack exact preview and compare payload SHA-256.'
$unpackLog=Join-Path $target 'unpack.log'
& $ace unpack $preview $roundtrip *> $unpackLog
$unpackCode=$LASTEXITCODE
if($unpackCode -ne 0) { Get-Content $unpackLog -Tail 80; throw "aceconv unpack failed: $unpackCode" }
$roundMap=FileMap $roundtrip
$missing=@($payloadMap.Keys | Where-Object { -not $roundMap.ContainsKey($_) })
$extra=@($roundMap.Keys | Where-Object { -not $payloadMap.ContainsKey($_) })
$mismatches=@()
foreach($r in $payloadMap.Keys) {
  if($roundMap.ContainsKey($r) -and $roundMap[$r] -ne $payloadMap[$r]) { $mismatches+=,$r }
}
if($roundMap.Count -ne 516 -or $missing.Count -ne 0 -or $extra.Count -ne 0 -or $mismatches.Count -ne 0) {
  throw "Roundtrip failed: files=$($roundMap.Count) missing=$($missing.Count) extra=$($extra.Count) mismatch=$($mismatches.Count)"
}
Write-Output "ROUNDTRIP_PASS FILES=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"

Write-Output 'INDEPENDENT BANK VERIFICATION: unpack bank from preview, then decompile.'
New-Item -ItemType Directory -Path (Join-Path $bankStage 'content\sfx') -Force | Out-Null
Copy-Item -LiteralPath $payloadBank -Destination (Join-Path $bankStage 'content\sfx\master_bank.bank')
Copy-Item -LiteralPath $stringsPath -Destination (Join-Path $bankStage 'content\sfx\master_bank.strings.bank')
$bankPackLog=Join-Path $target 'bank_only_pack.log'
& $ace pack $bankStage $bankOnly *> $bankPackLog
$bankPackCode=$LASTEXITCODE
if($bankPackCode -ne 0) { Get-Content $bankPackLog -Tail 80; throw "Bank-only pack failed: $bankPackCode" }
$bankDecompileLog=Join-Path $target 'bank_decompile.log'
& $ace fmod-decompile $bankOnly 'master_bank' $decompile *> $bankDecompileLog
$decompileCode=$LASTEXITCODE
if($decompileCode -ne 0) { Get-Content $bankDecompileLog -Tail 80; throw "Independent bank decompile failed: $decompileCode" }

$compiledGear=Join-Path $decompile 'metadata\Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml'
$compiledTx=Join-Path $decompile 'metadata\Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml'
$compiledPreset=Join-Path $decompile 'metadata\ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml'
foreach($p in @($compiledGear,$compiledTx,$compiledPreset)) { if(-not(Test-Path -LiteralPath $p)) { throw "Independent compiled metadata missing: $p" } }
$gearLog=Join-Path $target 'gearbox_bank_verification.log'
& python $verifier $payloadBank $gearUp $gearDown $lgrl $compiledGear *> $gearLog
$gearCode=$LASTEXITCODE
if($gearCode -ne 0) { Get-Content $gearLog -Tail 100; throw "Independent Gearbox verifier failed: $gearCode" }
Copy-Item -LiteralPath $gearLog -Destination (Join-Path $target 'gearbox_bank_verification.json') -Force
Write-Output 'GEARBOX_COMPILED_PASS'

$compiledTxDoc=Doc $compiledTx
$compiledTxMap=ObjMap $compiledTxDoc
$compiledMixer=$compiledTxMap[$txMixer]
if($null -eq $compiledMixer) { throw 'Compiled Transmission MixerInput missing.' }
$compiledMixerVolume=$compiledMixer.SelectSingleNode("property[@name='volume']/value")
if($null -ne $compiledMixerVolume -and [Math]::Abs([double]$compiledMixerVolume.InnerText) -gt 0.0001) { throw 'Compiled Transmission MixerInput is not 0 dB.' }
$compiledFade=$compiledTxMap[$txCurve]
$compiledFadeRows=Rows $compiledFade $compiledTxMap
if($compiledFadeRows.Count -ne 2 -or $compiledFadeRows[0].X -ne 110 -or $compiledFadeRows[0].Y -ne -80 -or $compiledFadeRows[1].X -ne 125 -or $compiledFadeRows[1].Y -ne 0) {
  throw 'Compiled Transmission fade coordinates differ from target.'
}
$compiledSpeedCurves=@()
foreach($c in $compiledTxDoc.SelectNodes('/objects/object[@class="AutomationCurve"]')) {
  $r=$c.SelectSingleNode("relationship[@name='parameter']/destination")
  if($null -ne $r -and $r.InnerText -eq $txParam -and $c.GetAttribute('id') -ne $txCurve) { $compiledSpeedCurves+=,$c }
}
if($compiledSpeedCurves.Count -ne 311) { throw "Compiled drivetrain_speed curves count changed: $($compiledSpeedCurves.Count)" }
$compiledParamDoc=Doc $compiledPreset
$compiledParam=$compiledParamDoc.SelectSingleNode("/objects/object[@id='$txParam']")
if($null -eq $compiledParam -or [double](Val $compiledParam 'minimum') -ne 110 -or [double](Val $compiledParam 'maximum') -ne 410 -or [double](Val $compiledParam 'initialValue') -ne 150) {
  throw 'Compiled drivetrain_speed preset mismatch.'
}
Write-Output 'TRANSMISSION_COMPILED_PASS RANGE=110..410 CURVES=311 MIXERINPUT=0 FADE=110:-80/125:0'

Write-Output 'PRESERVATION: compare compiled metadata and decoded PCM with V7.4.'
$oldMeta=FileMap (Join-Path $v74Decompile 'metadata')
$newMeta=FileMap (Join-Path $decompile 'metadata')
$compiledMetaDiff=@()
foreach($r in $oldMeta.Keys) {
  if(-not $newMeta.ContainsKey($r)) { if($r -eq 'ParameterPreset\{43c728b2-bae1-4865-addc-dc3a5cfa33b6}.xml') { $compiledMetaDiff+=,$r; continue } else { throw "Compiled metadata removed: $r" } }
  if($oldMeta[$r] -ne $newMeta[$r]) { $compiledMetaDiff+=,$r }
}
foreach($r in $newMeta.Keys) { if(-not $oldMeta.ContainsKey($r)) { throw "Compiled metadata added: $r" } }
$compiledMetaDiff=@($compiledMetaDiff | Sort-Object)
$allowedCompiled=@(
  'Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml',
  'Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml',
  'ParameterPreset\{51f1fed2-bdf6-4367-8b5d-5b8d5d3b18eb}.xml',
  'ParameterPreset\{43c728b2-bae1-4865-addc-dc3a5cfa33b6}.xml'
)
$unexpectedCompiled=@($compiledMetaDiff | Where-Object { $_ -notin $allowedCompiled })
if($unexpectedCompiled.Count) { throw "Unexpected compiled metadata changes: $($unexpectedCompiled -join ',')" }
foreach($r in @($oldMeta.Keys | Where-Object { $_ -match '^Event\\' -and $_ -notin @('Event\{f1a4c148-e104-496d-ab2a-3fd4101b3372}.xml','Event\{93f0f0bf-1513-4407-b3e7-a25cd4d9e41a}.xml') })) {
  if($oldMeta[$r] -ne $newMeta[$r]) { throw "Untouched compiled Event changed: $r" }
}
$compiledMetaDiff | ForEach-Object {
  [pscustomobject]@{file=$_;v7_4_sha256=$oldMeta[$_];v7_5_sha256=$newMeta[$_];result='EXPECTED'}
} | Export-Csv (Join-Path $target 'compiled_metadata_diff.csv') -NoTypeInformation -Encoding UTF8
$oldAssets=FileMap (Join-Path $v74Decompile 'assets\master_bank')
$newAssets=FileMap (Join-Path $decompile 'assets\master_bank')
if($oldAssets.Count -ne $newAssets.Count) { throw "Decoded PCM asset count changed: $($oldAssets.Count) vs $($newAssets.Count)" }
$pcmRows=@()
foreach($r in $oldAssets.Keys) {
  if(-not $newAssets.ContainsKey($r) -or $oldAssets[$r] -ne $newAssets[$r]) { throw "Decoded PCM changed: $r" }
  $f=Get-Item -LiteralPath (Join-Path (Join-Path $decompile 'assets\master_bank') $r)
  $pcmRows+=,[pscustomobject]@{file=$r;bytes=$f.Length;sha256=$newAssets[$r];result='IDENTICAL'}
}
$pcmRows | Export-Csv (Join-Path $target 'compiled_pcm_hashes.csv') -NoTypeInformation -Encoding UTF8
Write-Output "PRESERVATION_PASS COMPILED_METADATA_DIFFS=$($compiledMetaDiff.Count) DECODED_PCM_IDENTICAL=$($pcmRows.Count)"

Write-Output 'FINAL RECORDS: manifest and Traditional Chinese report.'
$packageHash=Sha $preview
$bankHash=Sha $payloadBank
$stringsFinalHash=Sha $stringsPath
if($stringsFinalHash -ne $stringsHash) { throw 'Strings bank SHA-256 changed.' }
$manifest=[ordered]@{
  version='V7.5'
  base_version='V7.4'
  base_project=$base
  base_preview_sha256=$basePreviewHash
  built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
  build_tool=$ace
  aceconv_bank_vorbis='0.8'
  Transmission=[ordered]@{
    drivetrain_speed_minimum='60 -> 110'
    drivetrain_speed_maximum='360 -> 410'
    initial_value=150
    existing_drivetrain_speed_curves=$speedCurves.Count
    curve_coordinates_unchanged=$true
    MixerInput_volume_db=0
    EventMixerMaster_fade=[ordered]@{start_speed=110;start_db=-80;zero_speed=125;zero_db=0;interpolation='linear'}
    source_result='PASS'
    compiled_result='PASS'
  }
  Gearbox=[ordered]@{
    removed_parameter='Lgrl'
    removed_parameter_proxy=$proxyId
    removed_parameter_conditions=$conditionIds
    multisounds=2
    sounds_per_multisound=4
    shuffle_play_mode=2
    max_playback_count=1
    weights_per_multisound=@(25,25,25,25)
    parent_volume_db=3
    binary_instrument_bytes=162
    source_result='PASS'
    compiled_result='PASS'
  }
  preserved=[ordered]@{
    source_metadata_changed=$metaDiff
    source_audio_assets_unchanged=$true
    compiled_metadata_changed=$compiledMetaDiff
    decoded_pcm_files=$pcmRows.Count
    decoded_pcm_sha256_all_identical=$true
    payload_files=$payloadMap.Count
    only_payload_file_changed='content/cars/us_ferrari_sf_25/sfx/master_bank.bank'
    strings_bank_sha256=$stringsFinalHash
    strings_bank_matches_v7_4=($stringsFinalHash -eq $stringsHash)
  }
  check_car=[ordered]@{
    baseline_errors=$baseErrors;baseline_warnings=$baseWarnings
    v7_5_errors=$newErrors;v7_5_warnings=$newWarnings
    diagnostic_differences=$diagDiff.Count
    baseline_exit_code=$baseCheckCode;preview_exit_code=$newCheckCode
    result='PASS'
  }
  roundtrip=[ordered]@{
    payload_files=$payloadMap.Count;roundtrip_files=$roundMap.Count
    missing=$missing.Count;extra=$extra.Count;sha256_mismatches=$mismatches.Count
    result='PASS'
  }
  package=[ordered]@{
    path=$preview;bytes=(Get-Item -LiteralPath $preview).Length
    sha256=$packageHash;master_bank_sha256=$bankHash;strings_bank_sha256=$stringsFinalHash
  }
  source_v7_4=[ordered]@{files=$sourceSnap.Count;unchanged_failures=0;timestamps_manually_modified=$false}
  installed=$false
  in_game_tested=$false
}
$manifest | ConvertTo-Json -Depth 24 | Set-Content (Join-Path $target 'V7.5_manifest.json') -Encoding UTF8

$report=@(
  '# Ferrari SF-25 Sound Edition V7.5 驗證報告'
  ''
  '日期：2026-12-12（Asia/Taipei）'
  '基底：僅使用 V7.4 專案及 V7.4 preview。'
  '建置：ACECM aceconv，ACECONV_BANK_VORBIS=0.8（Vorbis quality）。'
  '狀態：Preview 已建立並完成離線檢查；未安裝，未進行遊戲內聽感測試。'
  ''
  '## Transmission'
  ''
  'drivetrain_speed 範圍由 60..360 改為 110..410，initialValue 保留 150。原有 311 條 drivetrain_speed AutomationCurve 的物件內容與控制點座標逐一保持不變。'
  ''
  'MixerInput.volume 保持 0 dB。EventMixerMaster 音量自動化改為 110 時 -80 dB，110..125 線性提升，125 時到達 0 dB，之後維持 0 dB。'
  ''
  '## Gearbox'
  ''
  'gear_up 與 gear_dn 的 Lgrl ParameterCondition、兩個 triggerConditions 關係及專用 Lgrl ParameterProxy 已移除。保留兩個 MultiSound、各四個聲音項目、Shuffle mode、max playback count 1、25% × 4 權重與 +3 dB 父層音量。獨立反編譯確認條件資料已移除。'
  ''
  '## 保留與封裝'
  ''
  ('來源 metadata 僅三份檔案變更：'+($metaDiff -join '、')+'。來源 assets 全部 SHA-256 相同。')
  ('編譯 bank 與 V7.4 比對：預期 metadata 變更 '+$compiledMetaDiff.Count+' 項；解碼 PCM '+$pcmRows.Count+' 個檔案 SHA-256 全部相同。')
  ('封裝 payload '+$payloadMap.Count+' 個檔案，僅 master_bank.bank 改變；strings.bank 雜湊不變。')
  ''
  ('- check-car：V7.4 基準 '+$baseErrors+' errors / '+$baseWarnings+' warnings；V7.5 '+$newErrors+' errors / '+$newWarnings+' warnings；診斷差異 '+$diagDiff.Count+'。')
  ('- check-car exit code：V7.4 '+$baseCheckCode+'；V7.5 '+$newCheckCode+'。')
  ('- Roundtrip：'+$roundMap.Count+' 個檔案；missing 0、extra 0、SHA-256 mismatch 0。')
  '- V7.4 原始專案檔案雜湊、大小與 UTC 時間戳保持不變。'
  '- 不安裝 V7.5；沒有進行遊戲內執行或聽感測試。'
)
$report | Set-Content (Join-Path $target 'V7.5_verified_report_zh-TW.md') -Encoding UTF8
[ordered]@{result='PASS';package=$preview;package_sha256=$packageHash;files=$roundMap.Count;missing=0;extra=0;sha256_mismatches=0;aceconv_vorbis='0.8'} |
  ConvertTo-Json -Depth 8 | Set-Content (Join-Path $target 'roundtrip_report.json') -Encoding UTF8
@(
  'Ferrari SF-25 Sound Edition V7.5 preview'
  ('Base V7.4 preview SHA-256: '+$basePreviewHash)
  ('Preview: '+$preview)
  ('Preview SHA-256: '+$packageHash)
  ('Master bank SHA-256: '+$bankHash)
  ('Strings bank SHA-256: '+$stringsFinalHash)
  'Transmission: drivetrain_speed 110..410; 311 curves unchanged; initial 150; MixerInput 0 dB; fade 110:-80 dB to 125:0 dB.'
  'Gearbox: Lgrl conditions removed; 2 MultiSounds; Shuffle; 25% x 4; +3 dB.'
  ('check-car baseline '+$baseErrors+'/'+$baseWarnings+'; V7.5 '+$newErrors+'/'+$newWarnings+'; diff '+$diagDiff.Count)
  ('Roundtrip '+$roundMap.Count+' files; missing 0; extra 0; SHA-256 mismatch 0.')
  ('Decoded PCM assets unchanged: '+$pcmRows.Count)
  'Installed: false'
  'In-game test: not performed'
) | Set-Content (Join-Path $target 'build_log.txt') -Encoding UTF8

Write-Output 'ARCHIVE: copy preview and verification evidence to versions\V7.5.'
New-Item -ItemType Directory -Path $archive | Out-Null
$archiveNames=@(
  (Split-Path -Leaf $preview),'master_bank.bank','master_bank.strings.bank',
  'V7.5_manifest.json','V7.5_verified_report_zh-TW.md','build_log.txt',
  'build_sf25_audiofix_v7_5.ps1','verify_v7_5_gearbox_bank.py',
  'check-car_baseline_v7_4.txt','check-car_v7_5.txt','check-car_diff.txt',
  'roundtrip_report.json','payload_file_hashes.csv','event_scope_hashes.csv',
  'transmission_v7_5_gate.csv','gearbox_bank_verification.json','gearbox_bank_verification.log',
  'compiled_metadata_diff.csv','compiled_pcm_hashes.csv',
  'fmodbank_build.log','pack.log','unpack.log','bank_only_pack.log','bank_decompile.log'
)
foreach($name in $archiveNames) {
  $src=if($name -eq (Split-Path -Leaf $preview)){$preview}
    elseif($name -eq 'master_bank.bank'){$payloadBank}
    elseif($name -eq 'master_bank.strings.bank'){$stringsPath}
    elseif($name -eq 'build_sf25_audiofix_v7_5.ps1'){Join-Path $work 'build_sf25_audiofix_v7_5.ps1'}
    elseif($name -eq 'verify_v7_5_gearbox_bank.py'){$verifier}
    else{Join-Path $target $name}
  if(-not(Test-Path -LiteralPath $src)) { throw "Archive input missing: $src" }
  Copy-Item -LiteralPath $src -Destination $archive
}
$archiveRows=@()
foreach($f in Get-ChildItem -LiteralPath $archive -File | Sort-Object Name) {
  $archiveRows+=,[pscustomobject]@{file=$f.Name;bytes=$f.Length;sha256=(Sha $f.FullName)}
}
[ordered]@{
  version='V7.5';base_version='V7.4';archive_path=$archive
  created_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
  base_preview_sha256=$basePreviewHash;package_sha256=$packageHash;files=$archiveRows
  timestamps_manually_modified=$false;installed=$false
} | ConvertTo-Json -Depth 14 | Set-Content (Join-Path $archive 'archive_manifest.json') -Encoding UTF8
$sumLines=@()
foreach($f in Get-ChildItem -LiteralPath $archive -File | Where-Object Name -ne 'SHA256SUMS.txt' | Sort-Object Name) {
  $sumLines+=((Sha $f.FullName)+'  '+$f.Name)
}
$sumLines | Set-Content (Join-Path $archive 'SHA256SUMS.txt') -Encoding ASCII
$sumBad=@()
foreach($line in Get-Content (Join-Path $archive 'SHA256SUMS.txt')) {
  if($line -match '^([A-Fa-f0-9]{64})  (.+)$') {
    $h=$Matches[1].ToUpperInvariant();$n=$Matches[2];$p=Join-Path $archive $n
    if(-not(Test-Path -LiteralPath $p) -or (Sha $p) -ne $h) { $sumBad+=$n }
  } else { $sumBad+=('invalid:'+ $line) }
}
if($sumBad.Count) { throw "Archive hash verification failed: $($sumBad -join ',')" }
$sourceFinal=AssertSource $base $sourceSnap
if((Sha $basePreview) -ne $basePreviewHash) { throw 'V7.4 baseline preview changed.' }

Write-Output '--- V7.5 BUILD VERIFIED ---'
Write-Output "PROJECT=$target"
Write-Output "PREVIEW=$preview"
Write-Output "PACKAGE_BYTES=$((Get-Item $preview).Length)"
Write-Output "PACKAGE_SHA256=$packageHash"
Write-Output "MASTER_BANK_SHA256=$bankHash"
Write-Output "STRINGS_BANK_SHA256=$stringsFinalHash"
Write-Output "TRANSMISSION=PASS RANGE=110..410 CURVES=311 MIXERINPUT=0 FADE=110:-80/125:0"
Write-Output 'GEARBOX=PASS LGRL_REMOVED SHUFFLE=2 WEIGHTS=25x4 PARENT=+3dB'
Write-Output "CHECK_CAR=$baseErrors/$baseWarnings VS $newErrors/$newWarnings DIFF=$($diagDiff.Count)"
Write-Output "ROUNDTRIP=$($roundMap.Count) MISSING=0 EXTRA=0 SHA_MISMATCH=0"
Write-Output "PCM_IDENTICAL=$($pcmRows.Count) COMPILED_METADATA_DIFFS=$($compiledMetaDiff.Count)"
Write-Output "V7_4_SOURCE_FILES=$($sourceSnap.Count) UNCHANGED=$sourceFinal"
Write-Output "ARCHIVE=$archive FILES=$((Get-ChildItem $archive -File).Count) SHA256SUMS=$($sumLines.Count) VERIFIED=PASS"
Write-Output 'INSTALLED=FALSE'
