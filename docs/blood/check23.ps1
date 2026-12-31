#requires -Version 7
[CmdletBinding()]
param(
    [string]$Regression="$PSScriptRoot/regression23.csv",
    [string]$Versions="$PSScriptRoot/versions23.csv",
    [int]$Rounds=6,
    [switch]$FailOnSlowdown
)
$ErrorActionPreference='Stop'
function Get-BenchMedian([double[]]$Samples) {
    if(!$Samples.Count){throw 'Amostras ausentes'}
    $values=@($Samples|Sort-Object)
    ($values[[math]::Floor(($values.Count-1)/2)]+$values[[math]::Floor($values.Count/2)])/2
}
foreach($mode in 'regression','versions'){
    $baseline=$mode -eq 'regression'
    if($baseline){
        $data=Import-Csv -LiteralPath $Regression
        $names='r6','r8','Blood'
        $tasks='load','gpu20','gpu81','gpu324'
    }else{
        $data=Import-Csv -LiteralPath $Versions
        $names='Python','Qt','Blood'
        $tasks='version','reindex','search','show','doctor','cpu20','gpu20','gpu81','gpu324'
    }
    if($data.Count -ne $tasks.Count*$names.Count*$Rounds){throw "Número de amostras inválido em $mode"}
    foreach($task in $tasks){
        $times=@{}
        foreach($name in $names){
            $rows=@($data|Where-Object { $_.Task -eq $task -and $_.Engine -eq $name })
            if($rows.Count -ne $Rounds -or ($rows.Round|Sort-Object -Unique).Count -ne $Rounds){throw "$task $name rodadas incompletas"}
            foreach($row in $rows){
                if([int]$row.Round -lt 1 -or [int]$row.Round -gt $Rounds -or [long]$row.PeakBytes -le 0 -or [double]$row.WallMs -le 0){throw "$task $name amostra inválida"}
                if($task -match '^(cpu|gpu)'){
                    $device=if($task -eq 'cpu20'){'cpu'}else{'cuda'}
                    if($row.Device -ne $device -or $row.TextSHA256 -notmatch '^[0-9A-F]{64}$'){throw "$task $name saída inválida"}
                }
            }
            $times[$name]=Get-BenchMedian $rows.WallMs
            [pscustomobject]@{
                Serie=$mode
                Teste=$task
                Versao=$name
                MedianaMs=[math]::Round($times[$name],2)
                PicoMiB=[math]::Round((Get-BenchMedian $rows.PeakBytes)/1MB,2)
            }
        }
        if($baseline -and $task -like 'gpu*'){
            $outputs=@($data|Where-Object Task -eq $task|Select-Object -ExpandProperty TextSHA256 -Unique)
            if($outputs.Count -ne 1){throw "$task texto divergente nas revisões Blood"}
            if($times.Blood -gt 1.1*$times.r6){
                $detail="$task acima da r6 em mais de 10%. Repita a medição com a GPU ociosa."
                if($FailOnSlowdown){throw $detail}
                Write-Warning $detail
            }
        }
    }
}
