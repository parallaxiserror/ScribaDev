#requires -Version 7
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Frames,
    [string]$Reference="build/ui-four/cpp/reference",
    [switch]$UsePng,
    [string]$Csv="build/frame-audit.csv")
$ErrorActionPreference="Stop"
Add-Type -AssemblyName System.Drawing
if(-not ('ScribaImageCompare' -as [type])) {
    Add-Type -TypeDefinition @"
public static class ScribaImageCompare {
    public static long[] Errors(byte[] a,byte[] b){
        if(a.Length!=b.Length) throw new System.ArgumentException();
        long changed=0, absolute=0, squared=0, large=0;
        for(int i=0;i<a.Length;i+=4) {
            int x=System.Math.Abs(a[i]-b[i]);
            int y=System.Math.Abs(a[i+1]-b[i+1]);
            int z=System.Math.Abs(a[i+2]-b[i+2]);
            if((x|y|z)==0) continue;
            changed++;
            absolute+=x+y+z;
            squared+=x*x+y*y+z*z;
            if(x>16||y>16||z>16) large++;
        }
        return new long[]{changed,absolute,squared,large};
    }
}
"@
}
$results=foreach($file in Get-ChildItem $Reference -Recurse -Filter '*.png' -File){
    $theme=$file.Directory.Name
    $name=$file.BaseName
    $path=Join-Path $Frames "$theme/$name.bgra"
    $status='missing'
    $diff=$absolute=$squared=$large=$null
    if($UsePng){$path=[IO.Path]::ChangeExtension($path,".png")}
    $source=[Drawing.Bitmap]::new($file.FullName)
    try {
        $width=$source.Width
        $height=$source.Height
        if(Test-Path -LiteralPath $path){
            if($UsePng){
                $sourcePng=[Drawing.Bitmap]::new((Resolve-Path -LiteralPath $path).Path)
                try{
                    $bytes=[byte[]]::new(0)
                    if($sourcePng.Width -eq $width -and $sourcePng.Height -eq $height){
                        $bytes=[byte[]]::new(4*$width*$height)
                        $bounds=[Drawing.Rectangle]::new(0,0,$width,$height)
                        $pixels=$sourcePng.LockBits($bounds,"ReadOnly","Format32bppArgb")
                        try {[Runtime.InteropServices.Marshal]::Copy($pixels.Scan0,$bytes,0,$bytes.Length)}
                        finally {$sourcePng.UnlockBits($pixels)}
                    }
                } finally {$sourcePng.Dispose()}
            } else { $bytes=[IO.File]::ReadAllBytes($path) }
            if($bytes.Length -ne 4*$width*$height){$status='size'}
            else {
                $r=[Drawing.Rectangle]::new(0,0,$width,$height)
                $other=[byte[]]::new($bytes.Length)
                $data=$source.LockBits($r,"ReadOnly","Format32bppArgb")
                try {[Runtime.InteropServices.Marshal]::Copy($data.Scan0,$other,0,$other.Length)}
                finally {$source.UnlockBits($data)}
                $diff,$absolute,$squared,$large=[ScribaImageCompare]::Errors($other,$bytes)
                $status=if($diff){'different'}else{'identical'}
                if(!$UsePng){
                $bmp=[Drawing.Bitmap]::new($width,$height)
                try{
                    $data=$bmp.LockBits($r,"WriteOnly","Format32bppArgb")
                    try {[Runtime.InteropServices.Marshal]::Copy($bytes,0,$data.Scan0,$bytes.Length)}
                    finally {$bmp.UnlockBits($data)}
                    $bmp.Save([IO.Path]::ChangeExtension($path,'.png'),[Drawing.Imaging.ImageFormat]::Png)
                } finally {$bmp.Dispose()}
                }
            }
        }
        [pscustomobject]@{Theme=$theme;Scene=$name;Width=$width;Height=$height;Status=$status;DifferentRGB=$diff;Pixels=$width*$height;AbsoluteRGB=$absolute;SquaredRGB=$squared;Over16=$large}
    } finally {$source.Dispose()}
}
$results | Export-Csv -LiteralPath $Csv
$results|Group-Object Status|Select-Object Name,Count
$results|Where-Object Scene -eq home