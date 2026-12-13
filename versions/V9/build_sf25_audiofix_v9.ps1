$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
if (Get-Variable -Name PSNativeCommandUseErrorActionPreference -ErrorAction SilentlyContinue) {
    $PSNativeCommandUseErrorActionPreference = $false
}

$w = Join-Path (Get-Location).Path 'work'
$src = Join-Path $w 'sf25_audiofix_v8_8_project'
$srcPkg = Join-Path $w 'SF25_Experience_audiofix_v8_8_preview.kspkg'
$srcRound = Join-Path $w 'sf25_audiofix_v8_8_roundtrip'
$srcDec = Join-Path $w 'v8_8_bank_decompiled'
$dst = Join-Path $w 'sf25_audiofix_v9_project'
$pkg = Join-Path $w 'SF25_Experience_audiofix_v9_preview.kspkg'
$fmod = Join-Path $w 'sf25_audiofix_v9_fmodbank'
$round = Join-Path $w 'sf25_audiofix_v9_roundtrip'
$stage = Join-Path $w 'v9_bank_stage'
$bankPkg = Join-Path $w 'v9_bank_only.kspkg'
$dec = Join-Path $w 'v9_bank_decompiled'
$ace = Join-Path $env:LOCALAPPDATA 'ACECM\data\bundle\tools\aceconv.exe'
$bankRel = 'content\cars\us_ferrari_sf_25\sfx\master_bank.bank'
$stringsRel = 'content\cars\us_ferrari_sf_25\sfx\master_bank.strings.bank'
$events = @(
    [pscustomobject]@{ Name = 'engine_int'; Id = '{fcb4f89f-996d-4946-b2b9-a81b26367090}' },
    [pscustomobject]@{ Name = 'engine_ext'; Id = '{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}' }
)
$sha = [System.Security.Cryptography.SHA256]::Create()

function Need([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}
function Hash256([string]$Path) {
    (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash.ToUpperInvariant()
}
function Map([string]$Root) {
    $m = @{}
    foreach ($f in Get-ChildItem -LiteralPath $Root -File -Recurse) {
        $key = $f.FullName.Substring($Root.TrimEnd('\').Length).TrimStart('\')
        $m[$key] = Hash256 $f.FullName
    }
    return ,$m
}
function FileDiff($A, $B) {
    $rows = [System.Collections.Generic.List[object]]::new()
    foreach ($key in @(@($A.Keys) + @($B.Keys) | Sort-Object -Unique)) {
        if (-not $A.ContainsKey($key)) {
            $rows.Add([pscustomobject]@{ file = $key; status = 'ADDED'; before = ''; after = $B[$key] })
        } elseif (-not $B.ContainsKey($key)) {
            $rows.Add([pscustomobject]@{ file = $key; status = 'REMOVED'; before = $A[$key]; after = '' })
        } elseif ($A[$key] -ne $B[$key]) {
            $rows.Add([pscustomobject]@{ file = $key; status = 'CHANGED'; before = $A[$key]; after = $B[$key] })
        }
    }
    return $rows.ToArray()
}
function PropsSig([System.Xml.XmlNode]$Node) {
    $parts = [System.Collections.Generic.List[string]]::new()
    foreach ($property in $Node.SelectNodes('property')) {
        $valueNode = $property.SelectSingleNode('value')
        $value = if ($null -ne $valueNode) { $valueNode.InnerText } else { '' }
        $parts.Add($property.GetAttribute('name') + '=' + $value)
    }
    return ($parts -join '|')
}
function RelSig([System.Xml.XmlNode]$Node, [string[]]$Exclude) {
    $parts = [System.Collections.Generic.List[string]]::new()
    foreach ($relationship in $Node.SelectNodes('relationship')) {
        $name = $relationship.GetAttribute('name')
        if ($Exclude -contains $name) { continue }
        $destinations = @($relationship.SelectNodes('destination') | ForEach-Object { $_.InnerText.Trim() })
        $parts.Add($name + '=' + ($destinations -join ','))
    }
    return ($parts -join '|')
}
function EventAudit([string]$Path) {
    $doc = [System.Xml.XmlDocument]::new()
    $doc.PreserveWhitespace = $true
    $doc.Load((Resolve-Path -LiteralPath $Path).Path)
    $rawObjects = @($doc.SelectNodes('/objects/object'))
    $objectMap = @{}
    $uniqueObjects = [System.Collections.Generic.List[object]]::new()
    $seenDuplicateIds = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $duplicateObjectDefinitions = 0
    $duplicateObjectIdsByClass = @{}
    foreach ($obj in $rawObjects) {
        $id = $obj.GetAttribute('id')
        $class = $obj.GetAttribute('class')
        if ($objectMap.ContainsKey($id)) {
            $existing = $objectMap[$id]
            Need ($existing.GetAttribute('class') -ceq $class) "Duplicate object GUID changes class: $id"
            Need ($existing.OuterXml -ceq $obj.OuterXml) "Conflicting duplicate object definition: $id"
            $duplicateObjectDefinitions++
            if ($seenDuplicateIds.Add($id)) {
                if (-not $duplicateObjectIdsByClass.ContainsKey($class)) { $duplicateObjectIdsByClass[$class] = 0 }
                $duplicateObjectIdsByClass[$class]++
            }
            continue
        }
        $objectMap[$id] = $obj
        $uniqueObjects.Add($obj)
    }
    $objects = $uniqueObjects.ToArray()
    $owners = @{}
    $automators = @($objects | Where-Object { $_.GetAttribute('class') -eq 'Automator' })
    foreach ($automator in $automators) {
        $targetNode = $automator.SelectSingleNode('property[@name="nameOfPropertyBeingAutomated"]/value')
        Need ($null -ne $targetNode) "Automator target property missing: $($automator.GetAttribute('id'))"
        foreach ($reference in $automator.SelectNodes('relationship[@name="automationCurves"]/destination')) {
            $curveId = $reference.InnerText.Trim()
            if (-not $owners.ContainsKey($curveId)) { $owners[$curveId] = [System.Collections.Generic.List[object]]::new() }
            $owners[$curveId].Add([pscustomobject]@{ Id = $automator.GetAttribute('id'); Target = $targetNode.InnerText })
        }
    }

    $curveNodes = @($objects | Where-Object { $_.GetAttribute('class') -eq 'AutomationCurve' })
    $pointNodes = @($objects | Where-Object { $_.GetAttribute('class') -eq 'AutomationPoint' })
    $curveIds = @{}
    foreach ($curve in $curveNodes) { $curveIds[$curve.GetAttribute('id')] = $true }
    $groups = @{}
    $curveSignatures = @{}
    $ownerCounts = @{}
    $orphanCurves = 0
    $multiOwnerCurves = 0
    $unresolvedPoints = 0
    $pointRefCount = 0
    foreach ($curve in $curveNodes) {
        $curveId = $curve.GetAttribute('id')
        $parameterRefs = @($curve.SelectNodes('relationship[@name="parameter"]/destination'))
        Need ($parameterRefs.Count -eq 1) "Curve must have one parameter: $curveId"
        if (-not $owners.ContainsKey($curveId)) {
            $orphanCurves++
            $ownerCounts[$curveId] = 0
            $target = '__NO_OWNER__'
        } else {
            $ownerCounts[$curveId] = $owners[$curveId].Count
            if ($owners[$curveId].Count -gt 1) { $multiOwnerCurves++ }
            $target = $owners[$curveId][0].Target
        }
        $pointRefs = @($curve.SelectNodes('relationship[@name="automationPoints"]/destination'))
        $pointRefCount += $pointRefs.Count
        $signatureParts = [System.Collections.Generic.List[string]]::new()
        $signatureParts.Add('parameter=' + $parameterRefs[0].InnerText.Trim())
        $signatureParts.Add('target=' + $target)
        $signatureParts.Add('curveProperties=' + (PropsSig $curve))
        $signatureParts.Add('curveOtherRelationships=' + (RelSig $curve @('parameter','automationPoints')))
        $pointIds = [System.Collections.Generic.List[string]]::new()
        $index = 0
        foreach ($reference in $pointRefs) {
            $pointId = $reference.InnerText.Trim()
            $pointIds.Add($pointId)
            if (-not $objectMap.ContainsKey($pointId)) {
                $unresolvedPoints++
                $signatureParts.Add('MISSING_POINT=' + $pointId)
                continue
            }
            $point = $objectMap[$pointId]
            Need ($point.GetAttribute('class') -eq 'AutomationPoint') "Invalid point class: $pointId"
            $signatureParts.Add(('P' + $index + '=' + (PropsSig $point) + ';R=' + (RelSig $point @())))
            $index++
        }
        $signature = $signatureParts -join [string][char]10
        $hash = [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($signature))).Replace('-', '')
        $curveSignatures[$curveId] = $signature
        if (-not $groups.ContainsKey($hash)) { $groups[$hash] = [System.Collections.Generic.List[object]]::new() }
        $groups[$hash].Add([pscustomobject]@{ Id = $curveId; Signature = $signature; PointIds = $pointIds.ToArray(); Points = $pointRefs.Count })
    }

    $curveBackrefs = [System.Collections.Generic.List[object]]::new()
    $pointRefCounts = @{}
    foreach ($obj in $objects) {
        foreach ($relationship in $obj.SelectNodes('relationship')) {
            foreach ($destination in $relationship.SelectNodes('destination')) {
                $id = $destination.InnerText.Trim()
                if ($curveIds.ContainsKey($id)) {
                    $curveBackrefs.Add([pscustomobject]@{ Id = $id; OwnerClass = $obj.GetAttribute('class'); Relationship = $relationship.GetAttribute('name') })
                }
                if ($objectMap.ContainsKey($id) -and $objectMap[$id].GetAttribute('class') -eq 'AutomationPoint') {
                    if (-not $pointRefCounts.ContainsKey($id)) { $pointRefCounts[$id] = 0 }
                    $pointRefCounts[$id]++
                }
            }
        }
    }
    $orphanPoints = @($pointNodes | Where-Object { -not $pointRefCounts.ContainsKey($_.GetAttribute('id')) }).Count

    $automatorSemantics = @{}
    $automatorCurveRefs = 0
    foreach ($automator in $automators) {
        $parts = [System.Collections.Generic.List[string]]::new()
        $parts.Add('properties=' + (PropsSig $automator))
        $curveSemanticParts = [System.Collections.Generic.List[string]]::new()
        foreach ($reference in $automator.SelectNodes('relationship[@name="automationCurves"]/destination')) {
            $id = $reference.InnerText.Trim()
            Need ($curveSignatures.ContainsKey($id)) "Unresolved Automator curve: $id"
            $curveSemanticParts.Add($curveSignatures[$id])
            $automatorCurveRefs++
        }
        # FMOD may reorder automationCurves destinations while decompiling. Compare the per-Automator semantic multiset, preserving duplicate entries.
        $curveSemanticArray = $curveSemanticParts.ToArray()
        [System.Array]::Sort($curveSemanticArray, [System.StringComparer]::Ordinal)
        foreach ($curveSemantic in $curveSemanticArray) { $parts.Add('curve=' + $curveSemantic) }
        $automatorSemantics[$automator.GetAttribute('id')] = $parts -join [string][char]10
    }
    $otherObjects = @{}
    foreach ($obj in $objects) {
        if ($obj.GetAttribute('class') -in @('Automator','AutomationCurve','AutomationPoint')) { continue }
        $otherObjects[$obj.GetAttribute('id')] = $obj.GetAttribute('class') + '|' + (PropsSig $obj) + '|' + (RelSig $obj @())
    }
    return [pscustomobject]@{
        Doc = $doc; ObjectMap = $objectMap; Groups = $groups; CurveSignatures = $curveSignatures
        AutomatorSemantics = $automatorSemantics; OtherObjects = $otherObjects
        CurveBackrefs = $curveBackrefs.ToArray(); OwnerCounts = $ownerCounts
        RawObjects = $rawObjects.Count; Objects = $objects.Count; DuplicateObjectDefinitions = $duplicateObjectDefinitions
        DuplicateObjectIds = $seenDuplicateIds.Count; DuplicateObjectIdsByClass = $duplicateObjectIdsByClass
        Curves = $curveNodes.Count
        Points = $pointNodes.Count
        Automators = $automators.Count; CurveRefs = $automatorCurveRefs; PointRefs = $pointRefCount
        OrphanCurves = $orphanCurves; OrphanPoints = $orphanPoints
        MultiOwnerCurves = $multiOwnerCurves; UnresolvedPoints = $unresolvedPoints
    }
}

Write-Output 'V9 PREFLIGHT'
foreach ($path in @($src,$srcPkg,$srcRound,$srcDec,$ace)) { Need (Test-Path -LiteralPath $path) "Missing V8.8 input/tool: $path" }
foreach ($path in @($dst,$pkg,$fmod,$round,$stage,$bankPkg,$dec)) { Need (-not (Test-Path -LiteralPath $path)) "V9 output already exists: $path" }
$baseManifest = Get-Content (Join-Path $src 'V8.8_manifest.json') -Raw -Encoding UTF8 | ConvertFrom-Json
$baseHash = Hash256 $srcPkg
$baseBytes = (Get-Item -LiteralPath $srcPkg).Length
Need ($baseManifest.version -eq 'V8.8' -and $baseManifest.package.sha256 -eq $baseHash -and [long]$baseManifest.package.bytes -eq $baseBytes) 'V8.8 workspace package/manifest mismatch'
$basePayload = Map (Join-Path $src '_package_payload')
$baseRoundMap = Map $srcRound
$baseAssets = Map (Join-Path $src 'assets')
$baseMetadata = Map (Join-Path $src 'metadata')
$basePcm = Map (Join-Path $srcDec 'assets\master_bank')
$baseCompiledMetadata = Map (Join-Path $srcDec 'metadata')
Need ($basePayload.Count -eq 516 -and $baseRoundMap.Count -eq 516 -and (FileDiff $basePayload $baseRoundMap).Count -eq 0) 'V8.8 roundtrip baseline mismatch'
Need ($baseAssets.Count -eq 688 -and $basePcm.Count -eq 687) 'V8.8 asset/PCM baseline count mismatch'
Need ($baseManifest.preserved.strings_bank_sha256 -eq $basePayload[$stringsRel]) 'V8.8 strings bank hash mismatch'
$baseArchivePkg = 'D:\SF-25 Experience\versions\V8.8\SF25_Experience_audiofix_v8_8_preview.kspkg'
$baseArchiveHash = if (Test-Path $baseArchivePkg) { Hash256 $baseArchivePkg } else { '' }
$baseArchiveExpected = '04853E6EE8C3E74712A51388A603A74FA9B0EC95B658E3F7A20C16DA96D0CCA4'
$baseArchiveMatches = ($baseArchiveHash -eq $baseArchiveExpected)
Write-Output "BASE=PASS BYTES=$baseBytes SHA256=$baseHash PAYLOAD=516 ASSETS=688 PCM=687 V8_8_ARCHIVE_MATCH=$baseArchiveMatches"
if (-not $baseArchiveMatches) { Write-Warning "V8.8 archive copy differs from manifest/checksum: actual=$baseArchiveHash expected=$baseArchiveExpected. Using verified workspace copy." }

New-Item -ItemType Directory -Path $dst | Out-Null
foreach ($folder in @('assets','metadata','_bank','_package_payload')) { Copy-Item (Join-Path $src $folder) -Destination $dst -Recurse }
Copy-Item (Join-Path $src 'master_bank.fspro') -Destination $dst
$eventStats = [System.Collections.Generic.List[object]]::new()
foreach ($event in $events) {
    $relative = 'metadata\Event\' + $event.Id + '.xml'
    $eventPath = Join-Path $dst $relative
    $before = EventAudit $eventPath
    Need ($before.OrphanCurves -eq 0 -and $before.OrphanPoints -eq 0 -and $before.UnresolvedPoints -eq 0 -and $before.MultiOwnerCurves -eq 0) "Invalid curve/point ownership before dedup: $($event.Name)"
    Need ($before.CurveBackrefs.Count -eq $before.Curves -and $before.CurveRefs -eq $before.Curves) "Curve backreferences are not one-to-one: $($event.Name)"
    foreach ($ownerCount in $before.OwnerCounts.Values) { Need ($ownerCount -eq 1) "Curve has multiple owners: $($event.Name)" }
    foreach ($backref in $before.CurveBackrefs) { Need ($backref.OwnerClass -eq 'Automator' -and $backref.Relationship -eq 'automationCurves') "Unexpected curve reference owner: $($event.Name)" }

    $duplicateGroups = @($before.Groups.Values | Where-Object Count -gt 1)
    $redirect = @{}
    $duplicatePointIds = [System.Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    $removedCurves = 0
    $candidatePointRefs = 0
    foreach ($group in $duplicateGroups) {
        $canonical = $group[0]
        foreach ($member in $group) { Need ($member.Signature -ceq $canonical.Signature) "Curve signature hash collision: $($event.Name)" }
        for ($i = 1; $i -lt $group.Count; $i++) {
            $duplicate = $group[$i]
            $redirect[$duplicate.Id] = $canonical.Id
            $removedCurves++
            $candidatePointRefs += $duplicate.Points
            foreach ($pointId in $duplicate.PointIds) { [void]$duplicatePointIds.Add($pointId) }
        }
    }
    $redirectedRefs = 0
    foreach ($obj in $before.Doc.SelectNodes('/objects/object')) {
        foreach ($relationship in $obj.SelectNodes('relationship')) {
            foreach ($destination in $relationship.SelectNodes('destination')) {
                $oldId = $destination.InnerText.Trim()
                if ($redirect.ContainsKey($oldId)) {
                    Need ($obj.GetAttribute('class') -eq 'Automator' -and $relationship.GetAttribute('name') -eq 'automationCurves') "Refusing to redirect non-Automator curve reference: $oldId"
                    $destination.InnerText = $redirect[$oldId]
                    $redirectedRefs++
                }
            }
        }
    }
    Need ($redirectedRefs -eq $removedCurves) "Redirect count mismatch: $($event.Name)"
    foreach ($duplicateId in $redirect.Keys) { [void]$before.ObjectMap[$duplicateId].ParentNode.RemoveChild($before.ObjectMap[$duplicateId]) }

    $remainingRefs = @{}
    foreach ($destination in $before.Doc.SelectNodes('/objects/object/relationship/destination')) {
        $id = $destination.InnerText.Trim()
        if (-not $remainingRefs.ContainsKey($id)) { $remainingRefs[$id] = 0 }
        $remainingRefs[$id]++
    }
    $removedPoints = 0
    foreach ($pointId in $duplicatePointIds) {
        if (-not $remainingRefs.ContainsKey($pointId)) {
            $point = $before.ObjectMap[$pointId]
            Need ($null -ne $point -and $point.GetAttribute('class') -eq 'AutomationPoint') "Invalid orphan candidate point: $pointId"
            [void]$point.ParentNode.RemoveChild($point)
            $removedPoints++
        }
    }
    $before.Doc.Save($eventPath)
    $after = EventAudit $eventPath
    Need ($after.Curves -eq ($before.Curves - $removedCurves)) "Curve count mismatch after dedup: $($event.Name)"
    Need ($after.Points -eq ($before.Points - $removedPoints)) "Point count mismatch after dedup: $($event.Name)"
    Need ($after.Groups.Count -eq $after.Curves) "Duplicate curve signatures remain: $($event.Name)"
    Need ($after.OrphanCurves -eq 0 -and $after.OrphanPoints -eq 0 -and $after.UnresolvedPoints -eq 0) "Broken references after dedup: $($event.Name)"
    foreach ($ownerCount in $after.OwnerCounts.Values) { Need ($ownerCount -ge 1) "Orphan curve after dedup: $($event.Name)" }
    foreach ($backref in $after.CurveBackrefs) { Need ($backref.OwnerClass -eq 'Automator' -and $backref.Relationship -eq 'automationCurves') "Unexpected post-dedup curve reference owner: $($event.Name)" }
    Need ($after.CurveRefs -eq $before.CurveRefs -and $after.Automators -eq $before.Automators) "Automator reference counts changed: $($event.Name)"
    Need ($after.CurveBackrefs.Count -eq $after.CurveRefs) "Post-dedup curve backrefs mismatch: $($event.Name)"
    Need ($after.AutomatorSemantics.Count -eq $before.AutomatorSemantics.Count) "Automator set changed: $($event.Name)"
    foreach ($id in $before.AutomatorSemantics.Keys) { Need ($after.AutomatorSemantics.ContainsKey($id) -and $after.AutomatorSemantics[$id] -ceq $before.AutomatorSemantics[$id]) "Automator semantics changed: $($event.Name) $id" }
    Need ($after.OtherObjects.Count -eq $before.OtherObjects.Count) "Non-automation object count changed: $($event.Name)"
    foreach ($id in $before.OtherObjects.Keys) { Need ($after.OtherObjects.ContainsKey($id) -and $after.OtherObjects[$id] -ceq $before.OtherObjects[$id]) "Non-automation object changed: $($event.Name) $id" }

    Copy-Item $eventPath (Join-Path $dst ($event.Name + '_event_source_v9.xml'))
    Copy-Item (Join-Path $src $relative) (Join-Path $dst ($event.Name + '_event_source_v8_8.xml'))
    Copy-Item (Join-Path $srcDec $relative) (Join-Path $dst ($event.Name + '_event_decompiled_v8_8.xml'))
    $eventStats.Add([pscustomobject]@{
        event = $event.Name; original_objects = $before.Objects; final_objects = $after.Objects
        original_curves = $before.Curves; final_curves = $after.Curves; duplicate_groups = $duplicateGroups.Count
        removed_curves = $removedCurves; original_points = $before.Points; final_points = $after.Points
        removed_unreferenced_points = $removedPoints; candidate_duplicate_point_references = $candidatePointRefs
        remaining_shared_candidate_points = ($duplicatePointIds.Count - $removedPoints)
        automators = $after.Automators; automator_curve_references = $after.CurveRefs
        shared_curve_objects = $after.MultiOwnerCurves
        automator_semantics_identical = $true; non_automation_objects_identical = $true
    })
    Write-Output ("EVENT={0} CURVES={1}->{2} REMOVED={3} POINTS={4}->{5} REMOVED_POINTS={6} AUTOMATORS={7} SEMANTICS=IDENTICAL" -f $event.Name,$before.Curves,$after.Curves,$removedCurves,$before.Points,$after.Points,$removedPoints,$after.Automators)
}
$eventStats | Export-Csv (Join-Path $dst 'V9_curve_dedup_summary.csv') -NoTypeInformation -Encoding UTF8

$newAssets = Map (Join-Path $dst 'assets')
$newMetadata = Map (Join-Path $dst 'metadata')
$sourceDiff = @(FileDiff (Map (Join-Path $src 'metadata')) $newMetadata)
Need ((FileDiff $baseAssets $newAssets).Count -eq 0 -and $newAssets.Count -eq 688) 'V9 source assets changed'
Need ($sourceDiff.Count -eq 2 -and @($sourceDiff | Where-Object status -ne 'CHANGED').Count -eq 0) 'Only two engine Event metadata files may change'
foreach ($event in $events) { Need (@($sourceDiff | Where-Object file -eq ('Event\' + $event.Id + '.xml')).Count -eq 1) "Expected source Event XML change missing: $($event.Name)" }
Need ((FileDiff $basePayload (Map (Join-Path $dst '_package_payload'))).Count -eq 0) 'Payload changed before FMOD compile'
$sourceDiff | Export-Csv (Join-Path $dst 'source_metadata_diff.csv') -NoTypeInformation -Encoding UTF8

Write-Output 'COMPILE FMOD BANK'
$hadVorbis = Test-Path Env:ACECONV_BANK_VORBIS
$oldVorbis = $env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS = '0.8'
try {
    New-Item -ItemType Directory -Path $fmod | Out-Null
    & $ace fmodbank $dst $fmod *> (Join-Path $dst 'fmodbank_build.log')
    $fmodExit = $LASTEXITCODE
} finally {
    if ($hadVorbis) { $env:ACECONV_BANK_VORBIS = $oldVorbis } else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
Need ($fmodExit -eq 0) "aceconv fmodbank exit=$fmodExit"
$builtBank = Get-ChildItem $fmod -File -Recurse | Where-Object Name -eq 'master_bank_template.bank' | Select-Object -First 1
Need ($null -ne $builtBank -and $builtBank.Length -gt 0) 'Compiled master_bank_template.bank missing'
$payload = Join-Path $dst '_package_payload'
$payloadBank = Join-Path $payload $bankRel
$payloadStrings = Join-Path $payload $stringsRel
Copy-Item $builtBank.FullName (Join-Path $dst '_bank\master_bank_template.bank') -Force
Copy-Item $builtBank.FullName $payloadBank -Force
$newPayload = Map $payload
$payloadDiff = @(FileDiff $basePayload $newPayload)
Need ($newPayload.Count -eq 516 -and $payloadDiff.Count -eq 1 -and $payloadDiff[0].file -eq $bankRel -and $payloadDiff[0].status -eq 'CHANGED') 'Only master_bank.bank may change in payload'
Need ((Hash256 $payloadStrings) -eq $basePayload[$stringsRel]) 'master_bank.strings.bank changed'
$payloadRows = foreach ($key in ($newPayload.Keys | Sort-Object)) { [pscustomobject]@{ file = $key; bytes = (Get-Item (Join-Path $payload $key)).Length; sha256 = $newPayload[$key] } }
$payloadRows | Export-Csv (Join-Path $dst 'payload_file_hashes.csv') -NoTypeInformation -Encoding UTF8
$bankHash = Hash256 $payloadBank

Write-Output 'PACK PREVIEW AND ACECONV ROUNDTRIP'
$hadVorbis = Test-Path Env:ACECONV_BANK_VORBIS
$oldVorbis = $env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS = '0.8'
try {
    & $ace pack $payload $pkg *> (Join-Path $dst 'pack.log')
    $packExit = $LASTEXITCODE
} finally {
    if ($hadVorbis) { $env:ACECONV_BANK_VORBIS = $oldVorbis } else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
Need ($packExit -eq 0 -and (Test-Path $pkg)) "aceconv pack exit=$packExit"
$packageHash = Hash256 $pkg
$packageBytes = (Get-Item $pkg).Length
$hadVorbis = Test-Path Env:ACECONV_BANK_VORBIS
$oldVorbis = $env:ACECONV_BANK_VORBIS
$env:ACECONV_BANK_VORBIS = '0.8'
try {
    & $ace unpack $pkg $round *> (Join-Path $dst 'unpack.log')
    $unpackExit = $LASTEXITCODE
} finally {
    if ($hadVorbis) { $env:ACECONV_BANK_VORBIS = $oldVorbis } else { Remove-Item Env:ACECONV_BANK_VORBIS -ErrorAction SilentlyContinue }
}
Need ($unpackExit -eq 0 -and (Test-Path $round)) "aceconv unpack exit=$unpackExit"
$roundMap = Map $round
$roundDiff = @(FileDiff $newPayload $roundMap)
Need ($roundMap.Count -eq 516 -and $roundDiff.Count -eq 0) "Roundtrip mismatch: files=$($roundMap.Count) differences=$($roundDiff.Count)"
$roundRows = foreach ($key in ($roundMap.Keys | Sort-Object)) { [pscustomobject]@{ file = $key; payload_sha256 = $newPayload[$key]; unpacked_sha256 = $roundMap[$key]; result = 'IDENTICAL' } }
$roundRows | Export-Csv (Join-Path $dst 'roundtrip_file_hashes.csv') -NoTypeInformation -Encoding UTF8
[ordered]@{ result='PASS'; base_version='V8.8'; package=$pkg; package_sha256=$packageHash; files=516; added=0; removed=0; sha256_mismatches=0; aceconv_vorbis='0.8' } | ConvertTo-Json -Depth 8 | Set-Content (Join-Path $dst 'roundtrip_report.json') -Encoding UTF8

Write-Output 'BANK-ONLY PACK AND INDEPENDENT FMOD DECOMPILE'
New-Item -ItemType Directory -Path (Join-Path $stage 'content\sfx') -Force | Out-Null
Copy-Item $payloadBank (Join-Path $stage 'content\sfx\master_bank.bank')
Copy-Item $payloadStrings (Join-Path $stage 'content\sfx\master_bank.strings.bank')
& $ace pack $stage $bankPkg *> (Join-Path $dst 'bank_only_pack.log')
$bankPackExit = $LASTEXITCODE
Need ($bankPackExit -eq 0 -and (Test-Path $bankPkg)) "Bank-only pack exit=$bankPackExit"
& $ace fmod-decompile $bankPkg 'master_bank' $dec *> (Join-Path $dst 'bank_decompile.log')
$decompileExit = $LASTEXITCODE
Need ($decompileExit -eq 0 -and (Test-Path $dec)) "FMOD decompile exit=$decompileExit"

Write-Output 'VERIFY DECOMPILED METADATA AND PCM'
$compiledMetadata = Map (Join-Path $dec 'metadata')
$compiledDiff = @(FileDiff $baseCompiledMetadata $compiledMetadata)
Need ($compiledDiff.Count -eq 2 -and @($compiledDiff | Where-Object status -ne 'CHANGED').Count -eq 0) 'Compiled metadata must change only two engine Event XML files'
foreach ($event in $events) { Need (@($compiledDiff | Where-Object file -eq ('Event\' + $event.Id + '.xml')).Count -eq 1) "Expected compiled Event XML change missing: $($event.Name)" }
$compiledDiff | Export-Csv (Join-Path $dst 'compiled_metadata_diff.csv') -NoTypeInformation -Encoding UTF8
$newPcm = Map (Join-Path $dec 'assets\master_bank')
Need ($newPcm.Count -eq 687 -and (FileDiff $basePcm $newPcm).Count -eq 0) 'Decoded PCM differs from V8.8'
foreach ($event in $events) {
    $relative = 'metadata\Event\' + $event.Id + '.xml'
    $baseAudit = EventAudit (Join-Path $srcDec $relative)
    $newPath = Join-Path $dec $relative
    $newAudit = EventAudit $newPath
    $stat = @($eventStats | Where-Object event -eq $event.Name)[0]
    Need ($newAudit.Curves -eq $stat.final_curves -and $newAudit.Groups.Count -eq $newAudit.Curves) "Decompiled curve count/uniqueness mismatch: $($event.Name)"
    Need ($newAudit.OrphanCurves -eq 0 -and $newAudit.OrphanPoints -eq 0 -and $newAudit.UnresolvedPoints -eq 0) "Decompiled references are unresolved: $($event.Name)"
    foreach ($ownerCount in $newAudit.OwnerCounts.Values) { Need ($ownerCount -ge 1) "Decompiled orphan curve: $($event.Name)" }
    foreach ($backref in $newAudit.CurveBackrefs) { Need ($backref.OwnerClass -eq 'Automator' -and $backref.Relationship -eq 'automationCurves') "Unexpected decompiled curve reference owner: $($event.Name)" }
    Need ($newAudit.MultiOwnerCurves -eq $stat.shared_curve_objects) "Shared curve ownership changed after decompile: $($event.Name)"
    Need ($newAudit.Automators -eq $baseAudit.Automators -and $newAudit.CurveRefs -eq $baseAudit.CurveRefs) "Decompiled Automator counts changed: $($event.Name)"
    foreach ($id in $baseAudit.AutomatorSemantics.Keys) { Need ($newAudit.AutomatorSemantics.ContainsKey($id) -and $newAudit.AutomatorSemantics[$id] -ceq $baseAudit.AutomatorSemantics[$id]) "Decompiled Automator semantics changed: $($event.Name) $id" }
    Copy-Item $newPath (Join-Path $dst ($event.Name + '_event_decompiled_v9.xml'))
}
$sourceChangedPaths = @($sourceDiff | ForEach-Object file | Sort-Object)
$compiledChangedPaths = @($compiledDiff | ForEach-Object file | Sort-Object)
$beforeBytes = [long]((Get-Item (Join-Path $src 'metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml')).Length + (Get-Item (Join-Path $src 'metadata\Event\{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml')).Length)
$afterBytes = [long]((Get-Item (Join-Path $dst 'metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml')).Length + (Get-Item (Join-Path $dst 'metadata\Event\{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml')).Length)
$metadataReduction = $beforeBytes - $afterBytes
$curvesBefore = [int](($eventStats | Measure-Object original_curves -Sum).Sum)
$curvesAfter = [int](($eventStats | Measure-Object final_curves -Sum).Sum)
$curvesRemoved = [int](($eventStats | Measure-Object removed_curves -Sum).Sum)
$pointsBefore = [int](($eventStats | Measure-Object original_points -Sum).Sum)
$pointsAfter = [int](($eventStats | Measure-Object final_points -Sum).Sum)
$pointsRemoved = [int](($eventStats | Measure-Object removed_unreferenced_points -Sum).Sum)
$baseArchiveStatus = [ordered]@{ expected_sha256=$baseArchiveExpected; actual_sha256=$baseArchiveHash; matches_manifest_and_checksum_list=$baseArchiveMatches }
$manifest = [ordered]@{
    version='V9'; base_version='V8.8'; built_at_local=(Get-Date).ToString('yyyy-MM-ddTHH:mm:ss.fffK')
    source_preview_sha256=$baseHash; source_preview_bytes=$baseBytes; base_archive_integrity_observation=$baseArchiveStatus
    build_tool=$ace; aceconv_bank_vorbis='0.8'; events=@($eventStats)
    changes=[ordered]@{ scope='Exact semantic deduplication of AutomationCurve objects in engine_int and engine_ext'; source_metadata_changed_paths=$sourceChangedPaths; assets_changed=0; runtime_parameters_changed=0 }
    preserved=[ordered]@{ source_assets=688; source_asset_hash_mismatches=0; compiled_metadata_changed_paths=$compiledChangedPaths; decoded_pcm_files=687; decoded_pcm_hash_mismatches=0; automator_semantics_identical=$true; non_automation_objects_identical=$true; strings_bank_sha256=$newPayload[$stringsRel]; payload_files=516; payload_changed_file=$bankRel; event_metadata_reduction_bytes=$metadataReduction }
    roundtrip=[ordered]@{ files=516; added=0; removed=0; sha256_mismatches=0; result='PASS' }
    decompile=[ordered]@{ bank_only_pack_exit=$bankPackExit; fmod_decompile_exit=$decompileExit; compiled_metadata_differences=2; decoded_pcm_files=687; pcm_hash_mismatches=0; curves_unique_after_decompile=$true; automator_semantics_match_v8_8=$true; result='PASS' }
    package=[ordered]@{ path=$pkg; bytes=$packageBytes; sha256=$packageHash; bank_sha256=$bankHash }
    installed=$false; runtime_auditioned=$false
}
$manifest | ConvertTo-Json -Depth 24 | Set-Content (Join-Path $dst 'V9_manifest.json') -Encoding UTF8
$manifest | ConvertTo-Json -Depth 24 | Set-Content (Join-Path $dst 'build_manifest.json') -Encoding UTF8
[ordered]@{ version='V9'; base_version='V8.8'; change='Exact semantic AutomationCurve deduplication'; curves_before=$curvesBefore; curves_after=$curvesAfter; curves_removed=$curvesRemoved; points_before=$pointsBefore; points_after=$pointsAfter; points_removed=$pointsRemoved; automators_preserved=[int](($eventStats | Measure-Object automators -Sum).Sum); event_metadata_reduction_bytes=$metadataReduction; package_sha256=$packageHash; installed=$false; runtime_auditioned=$false } | ConvertTo-Json -Depth 12 | Set-Content (Join-Path $dst 'changes.json') -Encoding UTF8

$report = @(
    '# Ferrari SF-25 Sound Edition V9 驗證報告', '',
    '- 基底：V8.8 工作副本；SHA-256：' + $baseHash + '。',
    '- 修改範圍：僅 engine_int、engine_ext Event metadata 的 AutomationCurve 去重。',
    '', '## 曲線去重', '',
    '| Event | 原始曲線 | 最終曲線 | 移除曲線 | 原始點 | 最終點 | 移除點 | Automator | 共用曲線物件 |',
    '|---|---:|---:|---:|---:|---:|---:|---:|---:|',
    '| engine_int | ' + $eventStats[0].original_curves + ' | ' + $eventStats[0].final_curves + ' | ' + $eventStats[0].removed_curves + ' | ' + $eventStats[0].original_points + ' | ' + $eventStats[0].final_points + ' | ' + $eventStats[0].removed_unreferenced_points + ' | ' + $eventStats[0].automators + ' | ' + $eventStats[0].shared_curve_objects + ' |',
    '| engine_ext | ' + $eventStats[1].original_curves + ' | ' + $eventStats[1].final_curves + ' | ' + $eventStats[1].removed_curves + ' | ' + $eventStats[1].original_points + ' | ' + $eventStats[1].final_points + ' | ' + $eventStats[1].removed_unreferenced_points + ' | ' + $eventStats[1].automators + ' | ' + $eventStats[1].shared_curve_objects + ' |',
    '', '簽章包含 parameter GUID、Automator 目標屬性、曲線屬性與關係，以及依序排列的 AutomationPoint 屬性與關係。逐個 Automator 的解析後曲線語意及非自動化物件簽章均保持一致。',
    '完全相同的曲線會由多個 Automator 共用；這是去重的預期結果。每條曲線仍必須至少有一個 Automator 引用，且反編譯後的共用數量及逐個 Automator 語意必須一致。',
    '', '## 完整性與建置', '',
    '- Source metadata 只有兩個 engine Event XML 改變；688 個 source assets 雜湊不變。',
    '- Compiled metadata 只有兩個 engine Event XML 改變；687 個解碼 PCM 雜湊不變。',
    '- Package payload 516 檔只有 master_bank.bank 改變；strings.bank 不變。',
    '- aceconv pack/unpack roundtrip：516 files，新增 0、刪除 0、SHA-256 mismatch 0。',
    '- Bank-only pack/decompile exit：' + $bankPackExit + '/' + $decompileExit + '；反編譯後曲線簽章全數唯一，Automator 語意與 V8.8 相同。',
    '- Preview：' + $pkg,
    '- Package：' + $packageBytes + ' bytes；SHA-256：' + $packageHash,
    '- master_bank.bank SHA-256：' + $bankHash,
    '', '## V8.8 基底封存異常', '',
    '- V8.8 archive 實際 SHA-256：' + $baseArchiveHash + '；manifest／SHA256SUMS 記錄：' + $baseArchiveExpected + '。V9 使用與 V8.8 manifest 相符的工作副本。',
    '', '## 執行期狀態', '',
    '- 未安裝；未進行遊戲內播放、Profiler 或 A/B 聽感測試。',
    '- 共享 AutomationCurve 已通過編譯及獨立反編譯結構檢查，遊戲 runtime 行為仍待實際播放確認。'
)
$report | Set-Content (Join-Path $dst 'V9_verified_report_zh-TW.md') -Encoding UTF8
$gate = @(
    '# V9 Gate 表', '', '| 項目 | 驗收條件 | 結果 | 判定 |', '|---|---|---|---|',
    '| 基底 | V8.8 工作副本 SHA-256 與 manifest 相同 | ' + $baseHash + ' | PASS |',
    '| 去重範圍 | 僅兩個 engine Event XML | 2 files | PASS |',
    '| 曲線等價 | Automator 解析後曲線語意逐筆相同 | source/decompile | PASS |',
    '| 其他物件 | 非自動化物件簽章不變 | exact signatures | PASS |',
    '| 曲線唯一性 | 每個 Event 重複簽章數為 0 | source/decompile | PASS |',
    '| 共用曲線引用 | 每條曲線至少有一個 Automator；反編譯後共用數量一致 | ' + [int](($eventStats | Measure-Object shared_curve_objects -Sum).Sum) + ' shared objects | PASS |',
    '| Source assets | 688 files | SHA-256 mismatch 0 | PASS |',
    '| Compiled metadata | 只有兩個 engine Event XML 改變 | exact diff | PASS |',
    '| PCM | 687 files | SHA-256 mismatch 0 | PASS |',
    '| Package payload | 516 files；只有 master_bank.bank 改變 | exact diff | PASS |',
    '| aceconv roundtrip | 516 files；added/removed/hash mismatch=0 | PASS | PASS |',
    '| Bank-only decompile | exit 0/0；曲線唯一且 Automator 語意相同 | PASS | PASS |',
    '| 安裝 | 不安裝 | false | PASS |',
    '| Runtime 聽感 | 未執行遊戲內測試 | 待驗證 | PENDING |'
)
$gate | Set-Content (Join-Path $dst 'V9_gate_table_zh-TW.md') -Encoding UTF8
@('# Ferrari SF-25 Sound Edition V9 Preview', '', '- 基底：V8.8 Preview 工作副本。', '- 唯一修改：engine_int、engine_ext 的完全相同 AutomationCurve 去重。', '- 保留 Automator 數量、引用數、解析後曲線語意與所有非自動化物件；完全相同的曲線可被多個 Automator 共用。', '- 只移除確定無其他引用的重複 AutomationPoint。', '- 688 個 source assets、687 個解碼 PCM 雜湊不變。', '- Package payload 516 檔只有 master_bank.bank 改變；strings.bank 不變。', '- 516 檔 aceconv roundtrip 與獨立 bank-only FMOD decompile 通過。', '- 未安裝；遊戲內播放與 A/B 聽感尚未驗證。') | Set-Content (Join-Path $dst 'README.md') -Encoding UTF8
@('Ferrari SF-25 Sound Edition V9 Preview', 'Base_SHA256=' + $baseHash, 'Package=' + (Split-Path -Leaf $pkg), 'Bytes=' + $packageBytes, 'SHA256=' + $packageHash, 'Bank_SHA256=' + $bankHash, 'Engine_INT_Curves=' + $eventStats[0].original_curves + '->' + $eventStats[0].final_curves, 'Engine_EXT_Curves=' + $eventStats[1].original_curves + '->' + $eventStats[1].final_curves, 'Curves_Removed=' + $curvesRemoved, 'Points_Removed=' + $pointsRemoved, 'Automator_Semantics_Identical=true', 'Source_Assets=688;Hash_Mismatches=0', 'Roundtrip=516;Added=0;Removed=0;SHA256_Mismatch=0', 'BankOnlyPack_Exit=' + $bankPackExit, 'FMOD_Decompile_Exit=' + $decompileExit, 'Decoded_PCM=687;Hash_Mismatches=0', 'Installed=false', 'Runtime_Auditioned=false') | Set-Content (Join-Path $dst 'build_log.txt') -Encoding UTF8

Write-Output "FMODBANK=PASS EXIT=$fmodExit BANK_SHA256=$bankHash"
Write-Output "PACKAGE=PASS BYTES=$packageBytes SHA256=$packageHash"
Write-Output "CURVES=$curvesBefore->$curvesAfter REMOVED=$curvesRemoved POINTS=$pointsBefore->$pointsAfter REMOVED=$pointsRemoved EVENT_XML_REDUCTION_BYTES=$metadataReduction"
Write-Output 'ROUNDTRIP=PASS FILES=516 HASH_MISMATCH=0'
Write-Output "DECOMPILE=PASS BANK_ONLY_PACK=$bankPackExit FMOD_DECOMPILE=$decompileExit PCM=687/0"
Write-Output 'V9 BUILD COMPLETE INSTALL=FALSE'
