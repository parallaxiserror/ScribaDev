#requires -Version 7
param([string]$Reference='build/cpp',[string]$Candidate='build/port/cli')
$ErrorActionPreference='Stop'
if(!$IsWindows){throw "O comparador usa a referência Windows."}
Push-Location (Split-Path -Parent $PSScriptRoot)
$oldLocal=$env:LOCALAPPDATA
$oldHome=$env:HOME
try {
    $ref=(Resolve-Path "$Reference/scribadev.exe").Path
    $test=(Resolve-Path "$Candidate/scribadev.exe").Path
    if(Test-Path "$Candidate/scriba_desktop.dll"){throw 'Use o binário isolado em cli/ para impedir o carregamento do desktop.'}
    cmake "-Druntime=$Reference" -P native/check_qt_runtime.cmake
    if($LASTEXITCODE){throw "Runtime de referência incompleto"}
    $env:LOCALAPPDATA="$PWD/build/cli-test-$([guid]::NewGuid())"
    $env:HOME=$env:LOCALAPPDATA
    function Invoke-CliCheck([string]$Bin,[string[]]$Arguments) {
        $info=[Diagnostics.ProcessStartInfo]::new($Bin)
        $info.UseShellExecute=$false
        $info.CreateNoWindow=$true
        $info.RedirectStandardOutput=$info.RedirectStandardError=$true
        $info.StandardOutputEncoding=$info.StandardErrorEncoding=[Text.Encoding]::UTF8
        $info.Environment['PATH']="$env:SystemRoot\System32;$env:SystemRoot"
        $info.Environment['QT_QPA_PLATFORM']='offscreen'
        foreach($item in $Arguments){$info.ArgumentList.Add($item)}
        $p=[Diagnostics.Process]::Start($info)
        try {
            $stdout=$p.StandardOutput.ReadToEndAsync()
            $stderr=$p.StandardError.ReadToEndAsync()
            if(!$p.WaitForExit(20000)){$p.Kill($true); throw "Tempo excedido em $Arguments"}
            [pscustomobject]@{code=$p.ExitCode;out=$stdout.Result.ReplaceLineEndings();err=$stderr.Result.ReplaceLineEndings()}
        } finally {$p.Dispose()}
    }
$root="$($env:LOCALAPPDATA.Replace('\','/'))/reuniões de teste"
$dir="$env:LOCALAPPDATA/ScribaDev"
New-Item -ItemType Directory -Path $dir,"$root/2026/um","$root/dois","$root/test","$root/deleted","$root/empty" -Force|Out-Null
@"
[output]
recordings_dir = '$root'
[whisper]
live = true
"@ | Set-Content "$dir/config.toml"
'{"status":"done","title":"Reunião com ação","duration_seconds":125.2,"started_at":"2026-07-09T23:59:30","client":"A&B"}' | Set-Content "$root/2026/um/meta.json"
'{"status":"done","title":"Outra","started_at":"2026-07-10T11:00:00"}' | Set-Content "$root/dois/meta.json"
'{"test":true}' | Set-Content "$root/test/meta.json"
'{"status":"done"}' | Set-Content "$root/deleted/meta.json"
'' | Set-Content "$root/deleted/.deleted"
'{}' | Set-Content "$root/empty/meta.json"
@"
---
title: Reunião
---
# Reunião
## Participantes
- João (DEV)
## Ações
- [ ] Escrever o código
## Transcrição completa
Você falou.
"@ | Set-Content "$root/2026/um/notas.md"
'{"text":"Meu áudio","start":1.15}
{"text":"Fim","start":61.2}
{"text":"Parcial","start":700}' | Set-Content -NoNewline "$root/2026/um/mic.live.jsonl"
'{"start":1.15,"text":"Olá"}
{"start":0,"text":"Início"}
{"text":"Descartar","start":-2}
{invalid}' | Set-Content "$root/2026/um/loopback.live.jsonl"

    "[timesheet]`nenabled = true" | Add-Content "$dir/config.toml"
    foreach($cmd in @(
        @('timesheet','add','--client','Projeto Água','--start','10:00','--end','11:30','--date','2026-07-01','--extra','--project','OS-15'),
        @('timesheet','suggest','--key','teste','--origin','cli','--client','Área A','--start','12:00','--end','13:00','--date','2026-07-01'),
        @('reindex')
    )){
        $r=Invoke-CliCheck $ref $cmd
        if($r.code){throw "Falha na referência $cmd $r"}
    }
    $row=[pscustomobject]@{folder="$root/2026/um"}
    $n=0
    $bad=0
    foreach($params in @(@('reindex'),
    @('live','--pasta',"$root/2026/um",'--json'),
    @('live','--pasta',"$root/2026/um"),
    @('live','--pasta',"$root/2026/um",'--desde=30s','--json'),
    @('live','--pasta',"$root/dois"),
    @('live','--desde=1,2h'),
    @('live','--desde=1.e'),
    @('live','--desde'),
    @('live','-q'),
    @('--version'),
    @('--help'),
    @('show','1','--json','--transcript'),
    @('show','1','--json'),
    @('show','1','--transcript'),
    @('show',$row.folder,'--json'),
    @('show','99999'),
    @('show','1'),
    @('search'),
    @('search','--json'),
    @('search','--status='),
    @('search','--json','--since','2026-07-01','--until=2026-07-09'),
    @('search','--json','reunião'),
    @('search','--limit','-1','--json'),
    @('search','--limit=1','--json'),
    @('search','--participant','João','--json'),
    @('search','--json','OR'),
    @('search','--json','--','-1'),
    @('search','-c','x'),
    @('timesheet','--help'),
    @('timesheet','list','--month','2026-07'),
    @('timesheet','list','--month','2026-07','--json'),
    @('timesheet','list','--month','2026-07','--unposted'),
    @('timesheet','list','--month','2026-07','--suggested'),
    @('timesheet','list','--month','2026-07','--suggested','--unposted'),
    @('timesheet','list','--month=2026-01'),
    @('timesheet','list','--month=2026-23','--json'),
    @('timesheet','list','--month'),
    @('live','--help'))){
        $a=Invoke-CliCheck $ref $params
        $b=Invoke-CliCheck $test $params
        if($a.code -ne $b.code -or $a.out -cne $b.out -or $a.err -cne $b.err){
            Write-Warning "Diferença em $params  C++ $a  Blood $b"
            ++$bad
        }
        ++$n
    }
    # Compare separate databases so writes on one side cannot hide failures on the other.
    New-Item -Type Directory -Force "$root/crossing","$root/normal" | Out-Null
    '{"status":"done","started_at":"2026-07-10T23:30:00","ended_at":"2026-07-11T00:40:00","client":"ÁREA","title":"Fim de dia"}' | Set-Content "$root/crossing/meta.json"
    '{"status":"done","started_at":"2026-07-11T09:17:01","ended_at":"2026-07-11T10:29:00","client":"Pessoa","meeting_title":"Pauta"}' | Set-Content "$root/normal/meta.json"
    $ledgerCases=@(
        @('backup'),
        @('add','--client','  João   Ágil ','--date','2026-07-09','--start','09:10','--end','10:45','--project','OS nº 012','--extra','--desc','A&B <meet>'),
        @('add','--client','João Ágil','--date','2026-07-09','--start','11:15','--end','12:30','--compensar','--json'),
        @('suggest','--client','João Ágil','--date','2026-07-09','--start','13:10','--end','14:00','--key','a1'),
        @('suggest','--client','João Ágil','--date','2026-07-09','--start','13:15','--end','14:15','--key','a1','--desc','Nova'),
        @('suggest','--client','x'),
        @('add','--extra','--compensar'),
        @('add','--client','x','--start','23:59','--end','00:01'),
        @('add','--client','x','--date','2026-02-29','--json'),
        @('add','--client'),
        @('sync'),
        @('sync'),
        @('backup'),
        @('list','--month','2026-07'),
        @('list','--month','2026-07','--suggested'),
        @('list','--month','2026-07','--unposted')
    )
    $profiles=@("$dir/cpp.db","$dir/blood.db")
    foreach($op in $ledgerCases){
        $pair=foreach($k in 0,1){
            "[output]`nrecordings_dir = '$root'`n[timesheet]`nenabled = true`ndb_path = '$($profiles[$k])'" | Set-Content "$dir/config.toml"
            Invoke-CliCheck @($ref,$test)[$k] (@('timesheet')+$op)
        }
        $a,$b=$pair
        if($a.code -ne $b.code -or $a.out -cne $b.out -or $a.err -cne $b.err){
            Write-Warning "Diferença em timesheet $op  C++ $a  Blood $b"
            ++$bad
        }
        ++$n
    }
    foreach($month in '2026-07','2026-07','2026-01'){
        $hashes=@()
        $pair=foreach($k in 0,1){
            "[timesheet]`nenabled = true`ndb_path = '$($profiles[$k])'" | Set-Content "$dir/config.toml"
            $dest="$dir/export-$k"
            $result=Invoke-CliCheck @($ref,$test)[$k] @('timesheet','export','--month',$month,'--out',$dest)
            if($month -eq '2026-07'){
                if($result.code){throw "Erro ao exportar $result"}
                $path=$result.out.Trim().Substring('exportado: '.Length)
                $hashes+=(Get-FileHash -LiteralPath $path).Hash
                $result.out=Split-Path -Leaf $path
            }
            $result
        }
        $a,$b=$pair
        if($a.code -ne $b.code -or $a.out -cne $b.out -or $a.err -cne $b.err -or $hashes[0] -ne $hashes[1]){
            Write-Warning "Exportação divergente $month  $a  $b  $hashes"
            ++$bad
        }
        ++$n
    }
    # Exercise the stored workbook and a compressed variant with shared strings.
    $stored="$dir/export-0/Apontamento_2026-07.xlsx"
    $compressed="$dir/marco.xlsx"
    $src=[IO.Compression.ZipFile]::OpenRead($stored)
    $dst=[IO.Compression.ZipFile]::Open($compressed,'Create')
    try {
        foreach($entry in $src.Entries){
            $inputStream=[IO.StreamReader]::new($entry.Open())
            try { $xml=$inputStream.ReadToEnd() } finally { $inputStream.Dispose() }
            if($entry.FullName -eq 'xl/workbook.xml'){ $xml=$xml.Replace('2026-07','Março 26') }
            if($entry.FullName -eq 'xl/worksheets/sheet1.xml'){
                $xml=$xml.Replace('</sheetData>','<row r="4"><c r="A4"><v>17</v></c><c r="E4" t="s"><v>0</v></c></row></sheetData>')
            }
            $w=[IO.StreamWriter]::new($dst.CreateEntry($entry.FullName).Open())
            try { $w.Write($xml) } finally { $w.Dispose() }
        }
        $w=[IO.StreamWriter]::new($dst.CreateEntry('xl/sharedStrings.xml').Open())
        try { $w.Write('<sst><si><t>Feriado &amp; descanso</t></si></sst>') } finally { $w.Dispose() }
    } finally { $src.Dispose(); $dst.Dispose() }
    foreach($op in @(
        @('import',$stored,'--dry-run'),
        @('list','--month','2026-07'),
        @('import',$stored),
        @('import',$stored),
        @('list','--month','2026-07'),
        @('import',$compressed,'--dry-run'),
        @('import',$compressed),
        @('list','--month','2026-03'),
        @('import',"$dir/ausente.xlsx"),
        @('import')
    )){
        $pair=foreach($k in 0,1){
            "[timesheet]`nenabled = true`ndb_path = '$dir/import-$k.db'" | Set-Content "$dir/config.toml"
            Invoke-CliCheck @($ref,$test)[$k] (@('timesheet')+$op)
        }
        $a,$b=$pair
        if($a.code -ne $b.code -or $a.out -cne $b.out -or $a.err -cne $b.err){
            Write-Warning "Importação divergente $op  C++ $a  Blood $b"
            ++$bad
        }
        ++$n
    }
    "[output]`nrecordings_dir = '$root'`n[whisper]`nhotwords = 'ScribaDev, SAP, ZXP01, ZXM01, Área Azul'" | Set-Content "$dir/config.toml"
    '{"start":32,"text":"scríba dev e sap, tabela zê, zxp 01 e zx01, área azul!"}' | Add-Content "$root/2026/um/loopback.live.jsonl"
    foreach($params in @(@('live','--pasta',"$root/2026/um"),@('live','--json','--pasta',"$root/2026/um"))){
        $a=Invoke-CliCheck $ref $params
        $b=Invoke-CliCheck $test $params
        if($a.code -ne $b.code -or $a.out -cne $b.out -or $a.err -cne $b.err){
            Write-Warning "Vocabulário divergente $params  C++ $a  Blood $b"
            ++$bad
        }
        ++$n
    }
    if($bad){throw "$bad diferenças em $n chamadas"}
    $before=Invoke-CliCheck $test @('search','--json')
    if(($before.out | ConvertFrom-Json).Count -ne 2){throw 'Contagem inesperada'}
    '{' | Set-Content "$root/dois/meta.json"
    $failed=Invoke-CliCheck $test @('reindex')
    $after=Invoke-CliCheck $test @('search','--json')
    if(!$failed.code -or $after.code -or $before.out -cne $after.out){throw 'Falha na reversão da transação'}
    "$n chamadas equivalentes e reversão confirmada"
} finally {
    $env:HOME=$oldHome
    $env:LOCALAPPDATA=$oldLocal
    Pop-Location
}
