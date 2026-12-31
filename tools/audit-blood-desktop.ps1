#requires -Version 7
[CmdletBinding()]
param([Parameter(Mandatory)][string]$Frames,
    [string]$Reference="build/ui-four/cpp/reference",
    [string]$Csv="build/frame-audit.csv")
$ErrorActionPreference="Stop"
Add-Type -AssemblyName System.Drawing
if(-not ('ScribaImageCompare' -as [type])) {
    Add-Type -TypeDefinition @"
public static class ScribaImageCompare {
    public static int Different(byte[] a,byte[] b){
        if(a.Length!=b.Length) throw new System.ArgumentException();
        int changed=0;
        for(int i=0;i<a.Length;i+=4)
            if(a[i]!=b[i]||a[i+1]!=b[i+1]||a[i+2]!=b[i+2]) changed++;
        return changed;
    }
}
"@
}
$results=foreach($file in Get-ChildItem $Reference -Recurse -Filter '*.png' -File){
    $theme=$file.Directory.Name
    $name=$file.BaseName
    $path=Join-Path $Frames "$theme/$name.bgra"
    $status='missing'
    $diff=$null
    $source=[Drawing.Bitmap]::new($file.FullName)
    try {
        $width=$source.Width
        $height=$source.Height
        if(Test-Path -LiteralPath $path){
            $bytes=[IO.File]::ReadAllBytes($path)
            if($bytes.Length -ne 4*$width*$height){$status='size'}
            else {
                $r=[Drawing.Rectangle]::new(0,0,$width,$height)
                $other=[byte[]]::new($bytes.Length)
                $data=$source.LockBits($r,"ReadOnly","Format32bppArgb")
                try {[Runtime.InteropServices.Marshal]::Copy($data.Scan0,$other,0,$other.Length)}
                finally {$source.UnlockBits($data)}
                $diff=[ScribaImageCompare]::Different($other,$bytes)
                $status=if($diff){'different'}else{'identical'}
                $bmp=[Drawing.Bitmap]::new($width,$height)
                try{
                    $data=$bmp.LockBits($r,"WriteOnly","Format32bppArgb")
                    try {[Runtime.InteropServices.Marshal]::Copy($bytes,0,$data.Scan0,$bytes.Length)}
                    finally {$bmp.UnlockBits($data)}
                    $bmp.Save([IO.Path]::ChangeExtension($path,'.png'),[Drawing.Imaging.ImageFormat]::Png)
                } finally {$bmp.Dispose()}
            }
        }
        [pscustomobject]@{Theme=$theme;Scene=$name;Width=$width;Height=$height;Status=$status;DifferentRGB=$diff;Pixels=$width*$height}
    } finally {$source.Dispose()}
}
$results | Export-Csv -LiteralPath $Csv
$results|Group-Object Status|Select-Object Name,Count
$results|Where-Object Scene -eq home
