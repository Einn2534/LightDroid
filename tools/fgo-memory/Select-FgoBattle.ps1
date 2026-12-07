function Select-FgoBattle {
    param([object[]]$Candidates, [hashtable]$ServantIndex)
    $front=@();$rejected=@()
    foreach($candidate in $Candidates){
        $w=$candidate.Words
        if($w.Count -lt 180){throw 'Discovery fixture is missing the structure window'}
        # Window starts at HP-512. Offsets are derived from observed battle objects.
        $slot=[uint32]$w[41]       # HP-348
        $reserve=[uint32]$w[42]    # HP-344: observed -1 for active frontline
        $ordinal=[uint32]$w[43]    # HP-340
        $servantId=[uint32]$w[53] -bxor [uint32]$w[54] # HP-300 / HP-296
        if($slot -gt 2 -or $reserve -ne [uint32]::MaxValue -or $ordinal -ne $slot+1){
            $rejected+=@{address=$candidate.HpAddress;reason='not-observed-frontline-state';slot=$slot;reserve=$reserve;servantId=$servantId}
            continue
        }
        if($w[51] -ne 1 -or $w[37] -eq 0 -or $w[38] -eq 0 -or -not $ServantIndex.ContainsKey([string]$servantId)){
            $rejected+=@{address=$candidate.HpAddress;reason='unknown-type-or-servant';servantId=$servantId}
            continue
        }
        $front+=@{slot=[int]$slot;position=@('left','center','right')[$slot];servantId=$servantId;name=$ServantIndex[[string]$servantId].name;hp=$candidate.Hp;maxHp=$candidate.MaxHp;npRaw=$candidate.NpRaw;npPercent=$candidate.NpRaw/100.0;npDisplayPercent=[Math]::Floor($candidate.NpRaw/100.0);hpAddress=$candidate.HpAddress;typePointer=('{0:X8}{1:X8}' -f $w[38],$w[37])}
    }
    $duplicates=@($front|Group-Object slot|Where-Object Count -gt 1)
    $typeGroups=@($front|Group-Object typePointer)
    $status=if($duplicates.Count -or $typeGroups.Count -gt 1){'ambiguous'}elseif($front.Count -ne 3){'unavailable'}else{'matched'}
    @{status=$status;members=@($front|Sort-Object slot);rejected=$rejected;candidateCount=$Candidates.Count;reason=if($status -eq 'matched'){'three unique frontline slots with a shared runtime type'}else{'Cannot uniquely establish all three frontline slots'}}
}
