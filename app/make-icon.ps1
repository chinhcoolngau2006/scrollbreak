# Draws scrollbreak.ico from the logo code in ScrollbreakApp.cs. Run it after changing the logo.
$ErrorActionPreference = 'Stop'
Add-Type -Path "$PSScriptRoot\ScrollbreakApp.cs" -ReferencedAssemblies System.Windows.Forms, System.Drawing
$sizes = 16, 20, 24, 32, 40, 48, 64, 128, 256
$images = foreach ($size in $sizes) {
    $bitmap = [Mark]::Icon($size)
    $stream = New-Object IO.MemoryStream
    $bitmap.Save($stream, [Drawing.Imaging.ImageFormat]::Png)
    $bitmap.Dispose()
    , $stream.ToArray()
}
$out = New-Object IO.BinaryWriter([IO.File]::Create("$PSScriptRoot\scrollbreak.ico"))
$out.Write([uint16]0); $out.Write([uint16]1); $out.Write([uint16]$sizes.Count)
$offset = 6 + 16 * $sizes.Count
for ($i = 0; $i -lt $sizes.Count; $i++) {
    $edge = [byte]($sizes[$i] % 256)   # 0 means 256
    $out.Write($edge); $out.Write($edge); $out.Write([uint16]0); $out.Write([uint16]1); $out.Write([uint16]32)
    $out.Write([uint32]$images[$i].Length); $out.Write([uint32]$offset)
    $offset += $images[$i].Length
}
foreach ($image in $images) { $out.Write($image) }
$out.Close()
