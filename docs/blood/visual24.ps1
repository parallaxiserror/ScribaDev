#requires -Version 7
[CmdletBinding()]
param([string]$Root=$PSScriptRoot,[string]$Baseline=$PSScriptRoot,[switch]$Check)
$ErrorActionPreference='Stop'
function Get-ScribaVisualScore([object[]]$Rows,[string]$Scale) {
    $n=($Rows|Measure-Object Pixels -Sum).Sum
    $exact=($Rows|Measure-Object DifferentRGB -Sum).Sum
    $before=($Rows|Measure-Object Previous -Sum).Sum
    $over=($Rows|Measure-Object Over16 -Sum).Sum
    $sq=($Rows|Measure-Object SquaredRGB -Sum).Sum
    [pscustomobject]@{
        Scale=$Scale
        Pairs=$Rows.Count
        Identical=@($Rows|Where-Object DifferentRGB -eq 0).Count
        Exact95Pairs=@($Rows|Where-Object {20L*[long]$_.DifferentRGB -le [long]$_.Pixels}).Count
        Within16At95Pairs=@($Rows|Where-Object {20L*[long]$_.Over16 -le [long]$_.Pixels}).Count
        Improved=@($Rows|Where-Object {[long]$_.Previous -gt [long]$_.DifferentRGB}).Count
        Pixels=$n
        Different=$exact
        PreviousDifferent=$before
        R9ExactPct=[math]::Round(100*(1-$before/$n),4)
        R10ExactPct=[math]::Round(100*(1-$exact/$n),4)
        ReductionPct=[math]::Round(100*(1-$exact/$before),4)
        Within16Pct=[math]::Round(100*(1-$over/$n),4)
        RMSE=[math]::Round([math]::Sqrt($sq/(3*$n)),4)
    }
}
$all=foreach($z in 100,150){
    $old=@{}
    foreach($r in Import-Csv "$Baseline/visual21-$z.csv") {
        $old.Add("$($r.Theme)/$($r.Scene)",$r)
    }
    if($old.Count -ne 188){ throw "Incomplete reference $z" }
    foreach($r in Import-Csv "$Root/visual24-$z.csv") {
        $key="$($r.Theme)/$($r.Scene)"
        $ref=$old[$key]
        if(!$ref -or $ref.Width -ne $r.Width -or $ref.Height -ne $r.Height -or
           $r.Status -notin 'identical','different' -or [long]$r.Pixels -ne [long]$r.Width*[long]$r.Height -or
           $r.Over16 -eq '' -or [long]$r.Over16 -gt [long]$r.DifferentRGB -or
           [long]$r.DifferentRGB -gt [long]$r.Pixels){throw "Invalid comparison $z $key"}
        $old.Remove($key)
        $r|Add-Member -NotePropertyMembers @{Scale=$z;Previous=$ref.DifferentRGB} -PassThru
    }
    if($old.Count){throw "Missing comparisons $z"}
}
foreach($z in 100,150){ Get-ScribaVisualScore ($all|Where-Object Scale -eq $z) $z }
Get-ScribaVisualScore $all 'Total'
if($Check){
    foreach($r in $all){
        if([long]$r.DifferentRGB -gt [long]$r.Previous){throw "Pixel regression $($r.Scale) $($r.Theme) $($r.Scene)"}
    }
}
