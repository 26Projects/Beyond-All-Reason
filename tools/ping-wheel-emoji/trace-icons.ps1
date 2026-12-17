# SPDX-License-Identifier: GPL-2.0-or-later
param([string]$PreviewPath = (Join-Path $PSScriptRoot 'dist/native-drawings.png'))
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Drawing
Add-Type -ReferencedAssemblies System.Drawing.Common,System.Drawing.Primitives,System.Collections,System.Runtime -TypeDefinition @'
using System;
using System.IO;
using System.Drawing;
using System.Collections.Generic;
public static class IconTrace {
 public static Bitmap Load(string path) {
  if (!path.EndsWith(".dds")) return new Bitmap(path);
  byte[] data = File.ReadAllBytes(path);
  int width=BitConverter.ToInt32(data,16), height=BitConverter.ToInt32(data,12);
  if(BitConverter.ToInt32(data,84)!=0 || BitConverter.ToInt32(data,88)!=32) throw new Exception("Expected uncompressed RGBA DDS");
  Bitmap bitmap=new Bitmap(width,height);
  uint rm=BitConverter.ToUInt32(data,92),gm=BitConverter.ToUInt32(data,96),bm=BitConverter.ToUInt32(data,100),am=BitConverter.ToUInt32(data,104);
  for(int y=0;y<height;y++) for(int x=0;x<width;x++) {
   uint pixel=BitConverter.ToUInt32(data,128+4*(y*width+x));
   bitmap.SetPixel(x,y,Color.FromArgb(Channel(pixel,am,255),Channel(pixel,rm,0),Channel(pixel,gm,0),Channel(pixel,bm,0)));
  }
  return bitmap;
 }
 static int Channel(uint value,uint mask,int fallback) {
  if(mask==0)return fallback; int shift=0; while((mask&1)==0){mask>>=1;shift++;}
  return (int)(((value>>shift)&mask)*255/mask);
 }
 static double Distance(PointF p,PointF a,PointF b) {
  double dx=b.X-a.X,dy=b.Y-a.Y,d=dx*dx+dy*dy;
  double t=d==0?0:Math.Max(0,Math.Min(1,((p.X-a.X)*dx+(p.Y-a.Y)*dy)/d));
  return Math.Sqrt(Math.Pow(p.X-a.X-t*dx,2)+Math.Pow(p.Y-a.Y-t*dy,2));
 }
 static void Simplify(List<PointF> points,int first,int last,double tolerance,List<PointF> result) {
  double best=0;int index=first;
  for(int i=first+1;i<last;i++){double distance=Distance(points[i],points[first],points[last]);if(distance>best){best=distance;index=i;}}
  if(best>tolerance){Simplify(points,first,index,tolerance,result);Simplify(points,index,last,tolerance,result);}
  else result.Add(points[first]);
 }
 static List<List<PointF>> Contours(bool[,] mask,int width,int height) {
  var edges=new Dictionary<int,List<int>>();
  Action<int,int> add=(a,b)=>{if(!edges.ContainsKey(a))edges[a]=new List<int>();edges[a].Add(b);};
  int stride=width+1;
  for(int y=0;y<height;y++)for(int x=0;x<width;x++)if(mask[x,y]){
   int a=y*stride+x,b=a+1,c=b+stride,d=a+stride;
   if(y==0||!mask[x,y-1])add(a,b);if(x==width-1||!mask[x+1,y])add(b,c);
   if(y==height-1||!mask[x,y+1])add(c,d);if(x==0||!mask[x-1,y])add(d,a);
  }
  var paths=new List<List<PointF>>();
  while(edges.Count>0){int start=0;foreach(int key in edges.Keys){start=key;break;}
   int current=start;var points=new List<PointF>();
   do{points.Add(new PointF(current%stride,current/stride));if(!edges.ContainsKey(current))break;
    var next=edges[current];int end=next[next.Count-1];next.RemoveAt(next.Count-1);if(next.Count==0)edges.Remove(current);current=end;
   }while(current!=start);
   points.Add(points[0]);if(points.Count>=9)paths.Add(points);
  }
  return paths;
 }
 static double Area(List<PointF> path){double a=0;for(int i=1;i<path.Count;i++)a+=path[i-1].X*path[i].Y-path[i].X*path[i-1].Y;return Math.Abs(a/2);}
 public static List<float[]> Trace(Bitmap bitmap) {
  int left=bitmap.Width,top=bitmap.Height,right=0,bottom=0;
  bool transparent=false;
  for(int y=0;y<bitmap.Height;y++)for(int x=0;x<bitmap.Width;x++){
   var c=bitmap.GetPixel(x,y);if(c.A<128)transparent=true;
   if(c.A>32){left=Math.Min(left,x);right=Math.Max(right,x);top=Math.Min(top,y);bottom=Math.Max(bottom,y);}
  }
  int n=80;double span=Math.Max(right-left+1,bottom-top+1);
  double cx=(left+right)/2.0,cy=(top+bottom)/2.0;
  var colors=new Color[n,n];
  for(int y=0;y<n;y++)for(int x=0;x<n;x++){
   int sx=(int)Math.Round(cx+(x-39.5)*span/76),sy=(int)Math.Round(cy+(y-39.5)*span/76);
   colors[x,y]=sx>=0&&sy>=0&&sx<bitmap.Width&&sy<bitmap.Height?bitmap.GetPixel(sx,sy):Color.Transparent;
  }
  var paths=new List<List<PointF>>();
  foreach(int threshold in new int[]{0,170}) {
   var mask=new bool[n,n];
   for(int y=0;y<n;y++)for(int x=0;x<n;x++){
    var c=colors[x,y];double brightness=.299*c.R+.587*c.G+.114*c.B;
    bool foreground=c.A>64&&(transparent||(c.B>=c.G*.9&&c.B>=c.R*.9&&brightness>30));
    mask[x,y]=foreground&&(threshold==0||brightness>threshold);
   }
   var layer=Contours(mask,n,n);layer.Sort((a,b)=>Area(b).CompareTo(Area(a)));
   foreach(var path in layer)if(Area(path)>8)paths.Add(path);
  }
  var result=new List<float[]>();
  foreach(var path in paths){var simple=new List<PointF>();double tolerance=1.2;
   do{simple.Clear();Simplify(path,0,path.Count-1,tolerance,simple);simple.Add(path[path.Count-1]);tolerance*=1.3;}while(simple.Count>37&&tolerance<8);
   int segments=simple.Count-1;if(segments<3||result.Count+segments>72)continue;
   for(int i=1;i<simple.Count;i++)result.Add(new float[]{(simple[i-1].X-40)/80,(40-simple[i-1].Y)/80,(simple[i].X-40)/80,(40-simple[i].Y)/80});
  }
  return result;
 }
}
'@

$images = Join-Path $PSScriptRoot 'package/LuaUI/Images/emoji_wheel'
$icons = @('golden_cow','golden_fusion','golden_bull','golden_commander','bar_solar','bar_wind','bar_afus','bar_blitz','bar_grunt')
# Dark wind blades and red Grunt armor need explicit silhouettes against their terrain backgrounds.
$outlines = @{
 bar_solar = @(
  @(122,26,137,26,166,86,184,96,243,108,236,122,188,153,183,176,169,184,140,216,115,216,89,184,73,175,73,154,19,121,15,106,70,99,85,90,122,26),
  @(128,99,81,172,174,172,128,99), @(124,34,137,34,157,85,104,85,124,34),
  @(24,110,71,111,71,148,24,110), @(187,109,235,111,187,147,187,109),
  @(85,94,73,108,81,172,91,181,169,181,181,170,180,106,166,94,85,94),
  @(91,181,115,207,140,207,169,181), @(112,127,143,127), @(101,150,158,150)
 )
 bar_afus = @(
  @(130,43,159,50,180,71,188,101,181,130,160,151,130,159,100,152,79,130,72,101,80,72,101,51,130,43),
  @(130,43,131,159), @(72,101,188,101),
  @(77,55,55,18,44,12,36,30,44,65,61,85), @(181,64,201,16,215,12,224,30,210,73,192,86),
  @(66,146,44,156,52,180,78,186,93,208,128,227,166,208,182,186,207,175,216,151,194,139),
  @(78,163,97,180,128,190,160,180,181,162), @(97,180,93,208), @(160,180,166,208),
  @(106,62,94,93,107,128,130,145,155,127,168,96,154,63)
 )
 bar_wind = @(
  @(106,5,118,38,129,73,122,77,106,5),
  @(132,73,198,67,167,77,139,81,132,73),
  @(121,82,55,144,96,103,127,89,121,82),
  @(122,81,134,79,142,103,130,110,122,102,122,81),
  @(126,108,123,160,117,180), @(135,107,135,160,140,181),
  @(117,180,90,190,78,213,98,231,157,231,178,213,158,191,140,181,117,180),
  @(117,180,110,205,98,231), @(140,181,145,205,157,231), @(110,205,145,205)
 )
 bar_grunt = @(
  @(107,30,140,27,156,45,174,44,192,61,179,89,203,95,216,119,203,133,189,126,174,143,178,168,166,190,178,208,161,226,139,221,129,200,119,182,107,193,109,222,92,239,71,228,75,209,67,188,59,165,43,159,34,143,43,122,39,102,50,83,59,66,89,62,107,30),
  @(107,30,91,59,98,85,129,98,156,82,156,45),
  @(98,85,97,119,130,135,160,114,156,82),
  @(50,83,72,96,93,87), @(43,122,69,132,59,165),
  @(174,89,161,114,188,126), @(97,119,82,153,102,173,130,161,148,180,174,143),
  @(102,173,89,204), @(148,180,153,209)
 )
}
$output = [Collections.Generic.List[string]]::new()
$output.Add('-- Traced artwork retains each source icon license; see ATTRIBUTION.md.')
$output.Add('-- Generated silhouette and highlight contours; coordinates are centered in a unit square.')
$output.Add('return {')
$preview = [Drawing.Bitmap]::new(900,900)
$graphics = [Drawing.Graphics]::FromImage($preview)
$graphics.Clear([Drawing.Color]::FromArgb(22,27,34))
$pen = [Drawing.Pen]::new([Drawing.Color]::Gold,1.5)
$font = [Drawing.Font]::new('Arial',12)
try {
 for ($i=0; $i -lt $icons.Count; $i++) {
  $alias=$icons[$i]
  $extension=if($alias.StartsWith('golden_')){'.png'}else{'.dds'}
  $bitmap=[IconTrace]::Load((Join-Path $images ($alias+$extension)))
  try { $segments=[IconTrace]::Trace($bitmap) } finally { $bitmap.Dispose() }
  if($outlines.ContainsKey($alias)){
   $segments=[Collections.Generic.List[float[]]]::new()
   foreach($path in $outlines[$alias]){
    for($p=2;$p -lt $path.Count;$p+=2){
     $segments.Add([float[]]@((($path[$p-2]-128)/256),((128-$path[$p-1])/256),(($path[$p]-128)/256),((128-$path[$p+1])/256)))
    }
   }
  }
  if($segments.Count -lt 8){throw "Insufficient trace detail: $alias"}
  $output.Add("`t$alias = {")
  $cx=150+300*($i%3); $cy=145+300*[Math]::Floor($i/3)
  foreach($segment in $segments){
   $values=($segment | ForEach-Object {$_.ToString('0.0000',[Globalization.CultureInfo]::InvariantCulture)}) -join ', '
   $output.Add("`t`t{ $values },")
   $graphics.DrawLine($pen,[float]($cx+240*$segment[0]),[float]($cy-240*$segment[1]),[float]($cx+240*$segment[2]),[float]($cy-240*$segment[3]))
  }
  $output.Add("`t},")
  $graphics.DrawString("$alias ($($segments.Count) strokes)",$font,[Drawing.Brushes]::White,[float]($cx-125),[float]($cy+125))
  Write-Output "$alias : $($segments.Count) strokes"
 }
 $output.Add('}')
 [IO.File]::WriteAllLines((Join-Path $PSScriptRoot 'package/LuaUI/Include/emoji_wheel_traces.lua'),$output,[Text.UTF8Encoding]::new($false))
 New-Item -ItemType Directory -Path (Split-Path $PreviewPath) -Force | Out-Null
 $preview.Save($PreviewPath,[Drawing.Imaging.ImageFormat]::Png)
}
finally { $font.Dispose(); $pen.Dispose(); $graphics.Dispose(); $preview.Dispose() }
