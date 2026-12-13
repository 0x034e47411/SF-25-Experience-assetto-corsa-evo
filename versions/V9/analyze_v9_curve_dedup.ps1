$ErrorActionPreference = 'Stop'

function Get-PropsSig([System.Xml.XmlNode]$Node) {
    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($p in $Node.SelectNodes('property')) {
        $v = $p.SelectSingleNode('value')
        $value = if ($null -ne $v) { $v.InnerText } else { '' }
        $parts.Add($p.GetAttribute('name') + '=' + $value)
    }
    return ($parts -join '|')
}

function Get-RelSig([System.Xml.XmlNode]$Node, [string[]]$Exclude) {
    $parts = New-Object System.Collections.Generic.List[string]
    foreach ($r in $Node.SelectNodes('relationship')) {
        $name = $r.GetAttribute('name')
        if ($Exclude -contains $name) { continue }
        $destinations = @($r.SelectNodes('destination') | ForEach-Object { $_.InnerText.Trim() })
        $parts.Add($name + '=' + ($destinations -join ','))
    }
    return ($parts -join '|')
}

$sha = [System.Security.Cryptography.SHA256]::Create()
$events = @(
    @{ Name='engine_int'; Path='work\sf25_audiofix_v8_8_project\metadata\Event\{fcb4f89f-996d-4946-b2b9-a81b26367090}.xml' },
    @{ Name='engine_ext'; Path='work\sf25_audiofix_v8_8_project\metadata\Event\{bb0e4d6d-b7f8-4cd6-bbe9-eb6ffe455c28}.xml' }
)

foreach ($event in $events) {
    $doc = New-Object System.Xml.XmlDocument
    $doc.PreserveWhitespace = $true
    $doc.Load((Resolve-Path -LiteralPath $event.Path).Path)

    $objects = @($doc.SelectNodes('/objects/object'))
    $objectMap = @{}
    foreach ($obj in $objects) { $objectMap[$obj.GetAttribute('id')] = $obj }

    $owners = @{}
    foreach ($automator in $doc.SelectNodes('/objects/object[@class="Automator"]')) {
        $targetNode = $automator.SelectSingleNode('property[@name="nameOfPropertyBeingAutomated"]/value')
        $target = if ($targetNode) { $targetNode.InnerText } else { '<NO_TARGET>' }
        foreach ($ref in $automator.SelectNodes('relationship[@name="automationCurves"]/destination')) {
            $curveId = $ref.InnerText.Trim()
            if (!$owners.ContainsKey($curveId)) {
                $owners[$curveId] = New-Object System.Collections.Generic.List[string]
            }
            $owners[$curveId].Add($target)
        }
    }

    $groups = @{}
    $curveCount = 0
    $pointRefCount = 0
    $orphanCurves = 0
    $multiOwnerCurves = 0
    $unresolvedPoints = 0

    foreach ($curve in $doc.SelectNodes('/objects/object[@class="AutomationCurve"]')) {
        $curveCount++
        $curveId = $curve.GetAttribute('id')
        $parameterNode = $curve.SelectSingleNode('relationship[@name="parameter"]/destination')
        $parameterId = if ($parameterNode) { $parameterNode.InnerText.Trim() } else { '<NO_PARAMETER>' }

        $targetSignature = '<NO_OWNER>'
        if ($owners.ContainsKey($curveId)) {
            $targetSignature = (@($owners[$curveId] | Sort-Object -Unique) -join ',')
        }
        if ($targetSignature -eq '<NO_OWNER>') { $orphanCurves++ }
        if ($targetSignature.Contains(',')) { $multiOwnerCurves++ }

        $pointRefs = @($curve.SelectNodes('relationship[@name="automationPoints"]/destination'))
        $pointRefCount += $pointRefs.Count

        $signatureParts = New-Object System.Collections.Generic.List[string]
        $signatureParts.Add('parameter=' + $parameterId)
        $signatureParts.Add('target=' + $targetSignature)
        $signatureParts.Add('curveProperties=' + (Get-PropsSig $curve))
        $signatureParts.Add('curveOtherRelationships=' + (Get-RelSig $curve @('parameter','automationPoints')))

        $pointIndex = 0
        foreach ($pointRef in $pointRefs) {
            $pointId = $pointRef.InnerText.Trim()
            if (!$objectMap.ContainsKey($pointId)) {
                $unresolvedPoints++
                $signatureParts.Add('MISSING_POINT=' + $pointId)
                continue
            }

            $point = $objectMap[$pointId]
            $signatureParts.Add(('P' + $pointIndex + '=' + (Get-PropsSig $point) + ';R=' + (Get-RelSig $point @())))
            $pointIndex++
        }

        $signature = $signatureParts -join ([string][char]10)
        $hashBytes = $sha.ComputeHash([System.Text.Encoding]::UTF8.GetBytes($signature))
        $hash = [BitConverter]::ToString($hashBytes).Replace('-', '')

        if (!$groups.ContainsKey($hash)) {
            $groups[$hash] = New-Object System.Collections.Generic.List[object]
        }
        $groups[$hash].Add([pscustomobject]@{
            Id = $curveId
            Points = $pointRefs.Count
            Parameter = $parameterId
            Target = $targetSignature
        })
    }

    $duplicateGroups = @($groups.Values | Where-Object { $_.Count -gt 1 })
    $savedCurves = ($duplicateGroups | ForEach-Object { $_.Count - 1 } | Measure-Object -Sum).Sum
    $savedPoints = ($duplicateGroups | ForEach-Object { ($_.Count - 1) * $_[0].Points } | Measure-Object -Sum).Sum
    if ($null -eq $savedCurves) { $savedCurves = 0 }
    if ($null -eq $savedPoints) { $savedPoints = 0 }

    Write-Output ("EVENT={0} OBJECTS={1} CURVES={2} POINT_REFERENCES={3} UNIQUE_SIGNATURES={4} DUPLICATE_GROUPS={5} REUSABLE_CURVES={6} REUSABLE_POINT_OBJECTS={7} ORPHAN_CURVES={8} MULTIOWNER_CURVES={9} UNRESOLVED_POINTS={10}" -f $event.Name,$objects.Count,$curveCount,$pointRefCount,$groups.Count,$duplicateGroups.Count,$savedCurves,$savedPoints,$orphanCurves,$multiOwnerCurves,$unresolvedPoints)

    $duplicateGroups |
        Sort-Object Count -Descending |
        Select-Object -First 8 |
        ForEach-Object {
            Write-Output ("  GROUP_COUNT={0} POINTS={1} PARAMETER={2} TARGET={3} SAMPLE_IDS={4}" -f $_.Count,$_[0].Points,$_[0].Parameter,$_[0].Target,((@($_ | Select-Object -First 3 | ForEach-Object { $_.Id })) -join ','))
        }
}
