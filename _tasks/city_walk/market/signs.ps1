#Requires -Version 7
# SCN-02 原创矢量字牌和餐牌，直接绘制在 1024² 上。运行环境为 Windows，使用系统中文及日文字体。
using namespace System.Drawing
using namespace System.Drawing.Drawing2D
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
$dst = Join-Path $PSScriptRoot '../../../../美术资源/03_场景与植物/涩谷星灯街/market'
[void](New-Item -ItemType Directory -Force $dst)
$bmp = [Bitmap]::new(1024,1024)
$g = [Graphics]::FromImage($bmp)
$g.SmoothingMode = [SmoothingMode]::AntiAlias
$g.Clear([Color]::FromArgb(19,22,40))
$cream = 'FFEDC7'
$amber = 'FFB945'
$rose = 'FF2160'
$dark = '17172B'
$white = 'FFFAEB'
$brushes = @{}
function Ink($c) {
    if (!$brushes.ContainsKey($c)) { $brushes[$c]=[SolidBrush]::new([ColorTranslator]::FromHtml("#$c")) }
    return $brushes[$c]
}
function Rect($x,$y,$w,$h,$c) { $g.FillRectangle((Ink $c),[float]$x,[float]$y,[float]$w,[float]$h) }
function Oval($x,$y,$w,$h,$c) { $g.FillEllipse((Ink $c),[float]$x,[float]$y,[float]$w,[float]$h) }
function Glyph($x,$y,$w,$h,$s,$c,$font='微软雅黑',$style=1) {
    $path=[GraphicsPath]::new()
    $face=[FontFamily]::new($font)
    $path.AddString([string]$s,$face,$style,96,[PointF]::Empty,[StringFormat]::GenericTypographic)
    $b=$path.GetBounds()
    $m=[Matrix]::new()
    $m.Translate($x,$y)
    $m.Scale(($w/$b.Width),($h/$b.Height))
    $m.Translate(-$b.X,-$b.Y)
    $path.Transform($m)
    $g.FillPath((Ink $c),$path)
    $path.Dispose()
    $face.Dispose()
    $m.Dispose()
}
function StarMark($x,$y,$r,$c) {
    $p = for ($a=0;$a -lt 8;$a++) {
        $t=$a*[Math]::PI/4
        $d=if($a%2){.31*$r}else{$r}
        [PointF]::new(($x+$d*[Math]::Cos($t)),($y+$d*[Math]::Sin($t)))
    }
    $g.FillPolygon((Ink $c),[PointF[]]$p)
}
# 入口灯箱。两端折角箭头、内圈暖色灯泡和一列流星。
Rect 0 0 1024 192 '191A30'
Rect 5 5 1014 182 $rose
Rect 10 10 1004 172 '351D38'
for ($i=0;$i -lt 45;$i++) {
    foreach ($y in 17,169) { Oval (25+$i*22) $y 6 6 $amber }
}
foreach ($side in 1,-1) {
    $g.ResetTransform()
    $g.TranslateTransform((512-512*$side),0)
    $g.ScaleTransform($side,1)
    foreach ($x in 45,85,125) {
        Glyph $x 47 53 92 '❯' $rose 'Segoe UI Symbol' 0
    }
    StarMark 206 81 24 $amber
    StarMark 184 118 11 $cream
    StarMark 214 126 6 $rose
}
$g.ResetTransform()
Glyph 251 40 523 88 '星 灯 商 店 街' '9F214C'
Glyph 248 36 523 88 '星 灯 商 店 街' $cream
Glyph 286 139 452 17 'H O S H I A K A R I    •    M A R K E T' $amber 'Arial'
# 竖向袖招牌。单块 85x384，0–7 同时做门头。字体、角标、反白、单双边及分隔不同。
$names='星灯拉麺','汐音水族','朝日小町','桃の菓子','風鈴茶房','月見酒場','夜行音楽','串焼小屋','千鳥写真','深海文庫','猫と花店','銀河遊戯'
$latin='HOSHI  RAMEN','SHIONE AQUA','MACHI  24h','PEACH  PATISSERIE','FURIN TEA','TSUKIMI','YAKOU  RECORDS','SUMIBI  GRILL','CHIDORI','ABYSS  BOOKS','MIAO BLOOM','GINGA  ARCADE'
$bg='B71F27','037F99','FFF8DF','FEA1AD','164B43','FFB128','3E2455','F5EEE0','31467E','195D92','E2F099','EB3161'
$fg='FFF5C9','E7FEF2','077979','822547','F8F5D8','471A2B','FFD9F7','221820','FAF2CE','EFFFF9','295541','FFF8DD'
$hi='FFC355','68FFBF','FF642B','FFFDE6','E9C27A','E83E23','FF489A','D92F23','FEAE29','67EDCB','F7536D','6D1647'
$ico='麺','汐','24','桃','茶','月','音','串','写','本','花','遊'
for ($i=0;$i -lt 12;$i++) {
    $g.ResetTransform()
    $g.TranslateTransform(($i*85),192)
    $a=$bg[$i]
    $b=$fg[$i]
    $c=$hi[$i]
    $f=if ($i -in 4,5,7,8){'华文行楷'}else{'Yu Gothic'}
    Rect 0 0 85 384 $a
    if ($i%3 -ne 1) {
        Rect 4 5 77 374 $c
        Rect 7 8 71 368 $a
    } else {
        Rect 0 0 85 10 $c
        Rect 0 373 85 11 $c
    }
    Oval 16 18 53 53 $c
    Glyph 24 25 37 38 $ico[$i] $a 'Yu Gothic'
    for ($k=0;$k -lt 4;$k++) { Glyph 14 (87+$k*67) 57 55 $names[$i][$k] $b $f }
    Glyph 13 354 59 10 ($latin[$i].Split(' ')[0]) $b 'Arial'
    if ($i -ge 8) {continue}
    $g.ResetTransform()
    $g.TranslateTransform((($i%2)*384),(576+[Math]::Floor($i/2)*96))
    Rect 0 0 384 96 $a
    Rect 0 3 384 3 $c
    Rect 0 90 384 3 $c
    Oval 18 14 68 68 $c
    Glyph 28 24 48 48 $ico[$i] $a 'Yu Gothic'
    Glyph 106 13 246 49 $names[$i] $b $f
    Glyph 137 68 186 13 $latin[$i] $b 'Arial'
    StarMark 114 74 6 $c
    StarMark 346 74 6 $c
}
# 餐牌与水族馆活动海报，餐碗热汤、双黄蛋、叉烧、葱花及金鱼。
$g.ResetTransform()
$g.TranslateTransform(768,576)
Rect 0 0 256 224 '352330'
Rect 6 6 244 212 $cream
Rect 6 6 244 45 'BE3926'
Glyph 25 15 206 27 '自家製  星灯拉麺' $white 'Yu Gothic'
Oval 21 60 123 112 $dark
Oval 24 63 117 105 $white
Oval 29 68 107 94 '944421'
Oval 34 73 97 84 'EE982F'
foreach ($i in 0..6) { Oval (60+5*$i) (95+5*$i) 35 8 'FFCE6B' }
foreach ($i in 0,1) {
    Oval (42+12*$i) (76+17*$i) 51 36 'A14B31'
    Oval (46+12*$i) (80+17*$i) 43 28 'F59677'
    Oval (46+12*$i) (116+10*$i) 32 27 $white
    Oval (53+12*$i) (121+10*$i) 19 17 'FA781E'
    Rect (92+10*$i) (72+8*$i) 18 34 '293D38'
}
foreach ($i in 0..20){ Oval (76+($i*7)%38) (112+($i*17)%27) 7 7 '528516' }
Glyph 151 65 80 20 '濃厚豚骨' $dark 'Yu Gothic'
Glyph 151 94 81 39 '¥890' 'AA3524' 'Arial'
Glyph 151 146 81 14 '味玉入り' $dark 'Yu Gothic'
Glyph 24 184 208 17 'OPEN   11:00   -   23:30' $dark 'Arial'
$g.TranslateTransform(0,224)
Rect 0 0 256 224 '064669'
foreach ($i in 0..15) {
    $x=($i*37)%230
    $y=($i*67)%118
    Oval $x $y 12 12 '51EBDA'
    Oval ($x+2) ($y+2) 8 8 '064669'
}
foreach ($i in 0..2) {
    $x=30+$i*57
    $y=70-25*$i
    Oval $x $y 68 36 'FD7C57'
    Glyph ($x-21) ($y+2) 31 34 '▶' $cream 'Segoe UI Symbol' 0
    Oval ($x+43) ($y+7) 13 13 $white
    Oval ($x+49) ($y+9) 6 6 $dark
}
Glyph 23 123 210 41 '金魚の夏' $white 'Yu Gothic'
Glyph 29 181 194 19 'SHIONE   /   AQUA' '51EBDA' 'Arial'
$g.ResetTransform()
for ($i=0;$i -lt 12;$i++) {
    Rect ($i*64) 960 64 64 $bg[$i]
    Glyph ($i*64+7) 967 50 50 $ico[$i] $fg[$i] 'Yu Gothic'
}
$g.Dispose()
foreach ($item in $brushes.Values){$item.Dispose()}
$bmp.Save((Join-Path $dst 'walk_sign.png'),[Imaging.ImageFormat]::Png)
$bmp.Dispose()
