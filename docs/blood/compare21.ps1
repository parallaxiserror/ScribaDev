#requires -Version 7
[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Frames100,
    [Parameter(Mandatory)][string]$Frames150,
    [string]$Reference="build/ui-four/cpp",
    [string]$AuditPath=$PSScriptRoot,
    [string]$Output="dist/Blood-r7-comparacao.html",
    [ValidateSet("r7","r9","r10")][string]$Revision="r7"
)
$ErrorActionPreference='Stop'
Push-Location (Join-Path $PSScriptRoot '../..')
try {
    $rows=foreach($scale in 100,150) {
        $frames=if($scale -eq 100){$Frames100}else{$Frames150}
        $qt=if($scale -eq 100){"$Reference/reference"}else{"$Reference/scale-1.5/reference"}
        $version=if($Revision -eq "r10"){24}else{21}
        $baseline=@{}
        if($Revision -eq 'r10'){
            foreach($previous in Import-Csv "$PSScriptRoot/visual21-$scale.csv"){
                $baseline["$($previous.Theme)/$($previous.Scene)"]=[int]$previous.DifferentRGB
            }
        }
        foreach($line in Import-Csv "$AuditPath/visual$version-$scale.csv") {
            $path="$($line.Theme)/$($line.Scene).png"
            if($line.Status -notin 'different','identical'){throw $path}
            $pair=foreach($folder in $qt,$frames){
                [Convert]::ToBase64String([IO.File]::ReadAllBytes((Resolve-Path -LiteralPath "$folder/$path").Path))
            }
            [pscustomobject]@{scene=$line.Scene;theme=$line.Theme;scale=$scale;w=[int]$line.Width;h=[int]$line.Height;diff=[int]$line.DifferentRGB;old=$baseline["$($line.Theme)/$($line.Scene)"];large=$line.Over16;pair=$pair}
        }
    }
    if($rows.Count -ne 376){throw "Quantidade inesperada de comparações"}
    $html=@'
<!doctype html><html lang="pt-BR"><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>ScribaDev · Comparação visual</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#17191e;color:#f7f8ff;font:15px/1.4 system-ui,sans-serif}main{width:min(95%,1500px);margin:auto}
header,nav,.bar{display:flex;align-items:center;gap:12px;flex-wrap:wrap}header{justify-content:space-between;margin-top:14px}h1{font-size:21px}h1 span{font-weight:400;color:#b0b9c9}
button,select{color:inherit;background:#272a34;font:inherit;padding:7px 14px;border:1px solid #434959;border-radius:7px;cursor:pointer}button:hover,select:hover{border-color:#d9845f}
nav{margin:8px 0}label{font-size:13px;color:#b0b9c9}select{margin-left:8px;color:white}.bar{padding:10px 0 16px}input{flex:1;accent-color:#ee936e;cursor:ew-resize}
figure{position:relative;margin:0 auto 30px;max-width:100%;box-shadow:0 5px 26px #0006}img{display:block;width:100%}#top,#cut{position:absolute;top:0;bottom:0}#cut{width:2px;background:#ffad82;pointer-events:none}output{color:#ffad82;font-variant-numeric:tabular-nums}
figure.both{display:flex;gap:6px}figure.both img{width:calc(50% - 3px);height:auto}figure.both #top{position:static;order:-1;clip-path:none!important}figure.both #cut{display:none}
.metrics{display:flex;flex-wrap:wrap;gap:9px;margin:12px 0}.metrics span{background:#282b33;padding:.6rem .9rem;border-radius:6px;color:#c9c9d2;font-variant-numeric:tabular-nums}.metrics b{display:block;font-size:18px;color:#f2f4f8}small{color:#b3bbca}#map{display:block;max-width:100%;height:auto;margin:12px auto}#map[hidden]{display:none}
</style><main><header><h1>ScribaDev <span> / Comparação visual</span></h1><output id="summary"></output></header>
<section class="metrics" id="scores"></section>
<nav><button id="prev" aria-label="Anterior">←</button><button id="next" aria-label="Próxima">→</button>
<label>Tela<select id="scene"></select></label><label>Tema<select id="theme"></select></label><label>Escala<select id="scale"></select></label>
<label><input type="checkbox" id="both"> Lado a lado</label><button id="worst">Maior diferença neste tema</button><label><input type="checkbox" id="delta"> Mapa de diferenças</label></nav>
<div class="bar"><button id="qt">C++ / Qt</button><input id="split" aria-label="Posição do divisor" type="range" value="50"><button id="blood">Blood __REVISION__</button></div>
<figure id="frame"><img id="bottom" alt="Blood"><img id="top" alt="Referência Qt"><div id="cut"></div></figure>
<section id="details" hidden><small>O mapa usa azul para diferenças de até 16 níveis por canal, laranja para diferenças maiores e preto para pixels idênticos.</small><canvas id="map"></canvas></section></main>
<script>
const rows=__DATA__,get=id=>document.getElementById(id);
const scene=get("scene"),theme=get("theme"),scale=get("scale"),slider=get("split");
function split(){get("top").style.clipPath="inset(0 "+(100-slider.value)+"% 0 0)";get("cut").style.left=slider.value+"%";get("cut").hidden=slider.value==0||slider.value==100}
function group(){return rows.filter(r=>r.theme===theme.value&&r.scale==scale.value)}
let serial=0;
function score(n){return n.toLocaleString("pt-BR",{minimumFractionDigits:2,maximumFractionDigits:2})+"%"}
async function difference(r,generation){
 const panel=get("details");panel.hidden=!get("delta").checked;
 if(panel.hidden)return;
 const a=get("top"),b=get("bottom");
 try{await Promise.all([a.decode(),b.decode()])}catch(e){if(generation===serial)panel.hidden=true;return}
 if(generation!==serial)return;
 const canvas=get("map");canvas.width=r.w;canvas.height=r.h;
 const c=canvas.getContext("2d",{willReadFrequently:true});
 function pixels(img){c.clearRect(0,0,r.w,r.h);c.drawImage(img,0,0);return c.getImageData(0,0,r.w,r.h)}
 const left=pixels(a),right=pixels(b),out=c.createImageData(r.w,r.h);
 for(let i=0;i<out.data.length;i+=4){
   const d=Math.max(...[0,1,2].map(k=>Math.abs(left.data[i+k]-right.data[i+k])));
   out.data[i]=d>16?255:0;out.data[i+1]=d>16?142:d?92:0;out.data[i+2]=d>16?63:d?212:0;out.data[i+3]=255
 }
 c.putImageData(out,0,0)
}
function show(){
 const r=group().find(r=>r.scene===scene.value);const both=get("both").checked;get("frame").classList.toggle("both",both);get("frame").style.width=(both?2*r.w+6:r.w)+"px";slider.disabled=both;
 get("summary").textContent=r.w+" × "+r.h+"  ·  "+(100*r.diff/r.w/r.h).toLocaleString("pt-BR",{minimumFractionDigits:2,maximumFractionDigits:2})+"% dos pixels diferentes";
 get("top").src="data:image/png;base64,"+r.pair[0];get("bottom").src="data:image/png;base64,"+r.pair[1];split();
 if(r.old!=null){const pixels=r.w*r.h;get("scores").innerHTML=[["RGB idêntico · r9",score(100*(1-r.old/pixels))],["RGB idêntico · r10",score(100*(1-r.diff/pixels))],["Até 16 níveis por canal · r10",score(100*(1-r.large/pixels))],["Redução dos pixels divergentes",score(100*(1-r.diff/r.old))]].map(([label,value])=>"<span>"+label+"<b>"+value+"</b></span>").join("")}
 difference(r,++serial);
}
for(const el of [scene,theme,scale]){for(const val of new Set(rows.map(r=>r[el.id])))el.add(new Option(val+(el===scale?"%":""),val));el.onchange=show}
function move(n){scene.selectedIndex=(scene.selectedIndex+scene.length+n)%scene.length;show()}
get("prev").onclick=()=>move(-1);get("next").onclick=()=>move(1);slider.oninput=split;
get("delta").onchange=show;get("both").onchange=show;get("qt").onclick=()=>{get("both").checked=false;slider.value=100;show()};get("blood").onclick=()=>{get("both").checked=false;slider.value=0;show()};
get("worst").onclick=()=>{scene.value=group().sort((a,b)=>b.diff/b.w/b.h-a.diff/a.w/a.h)[0].scene;show()};
scene.value="settings-1";theme.value="claude";show()
</script></html>
'@
    $json=ConvertTo-Json -InputObject $rows -Depth 4 -Compress -EscapeHandling EscapeHtml
    $html.Replace('__REVISION__',$Revision).Replace('__DATA__',$json)|Set-Content -Encoding utf8 -LiteralPath $Output
    Get-Item -LiteralPath $Output | Select-Object Name,Length
} finally { Pop-Location }
