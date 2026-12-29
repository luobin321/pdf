param([string]$PdfPath, [string]$OutFile = (Join-Path $PSScriptRoot 'pages.txt'))
$ErrorActionPreference='Stop'
$p=$PdfPath
$bytes=[System.IO.File]::ReadAllBytes($p)
$latin=[System.Text.Encoding]::GetEncoding(28591)
$ascii=[System.Text.Encoding]::ASCII.GetString($bytes)

$objs=@{}
foreach($m in [regex]::Matches($ascii,'(?s)(?<!\d)(\d+)\s+0\s+obj\b')){
  $id=[int]$m.Groups[1].Value
  $objs[$id]=$m.Groups[1].Index + $m.Length
}
$objBytes=@{}
foreach($id in $objs.Keys){
  $start=$objs[$id]
  $e=$ascii.IndexOf('endobj',$start)
  $objBytes[$id]=$ascii.Substring($start,$e-$start)
}

function Get-Stream([int]$id){
  $b=$objBytes[$id]
  if(-not $b){return ''}
  $si=$b.IndexOf('stream')
  if($si -lt 0){return ''}
  # header text
  $hdr=$b.Substring(0,$si)
  $abs=$objs[$id]+$si+6
  while($bytes[$abs] -eq 13 -or $bytes[$abs] -eq 10){$abs++}
  $ei=$ascii.IndexOf('endstream',$abs)
  $end=$ei; while($end -gt $abs -and ($bytes[$end-1] -eq 10 -or $bytes[$end-1] -eq 13)){$end--}
  $len=$end-$abs
  if($len -le 0){return ''}
  $raw=$bytes[$abs..($abs+$len-1)]
  if($hdr -match '/FlateDecode'){
    try{
      $ms=New-Object System.IO.MemoryStream(,$raw); $ms.Position=2
      $ds=New-Object System.IO.Compression.DeflateStream($ms,[System.IO.Compression.CompressionMode]::Decompress)
      $out=New-Object System.IO.MemoryStream
      try{$ds.CopyTo($out)}catch{}
      return $latin.GetString($out.ToArray())
    }catch{return ''}
  }
  return $latin.GetString($raw)
}

function Decode-PDFText([string]$content){
  $sb=New-Object System.Text.StringBuilder
  # capture literal strings ( ... ) and hex <...>
  $i=0; $len=$content.Length
  while($i -lt $len){
    $c=$content[$i]
    if($c -eq '(' ){
      $i++; $s=New-Object System.Text.StringBuilder
      while($i -lt $len){
        $ch=$content[$i]
        if($ch -eq '\'){
          $i++
          if($i -ge $len){break}
          $nx=$content[$i]
          if($nx -ge '0' -and $nx -le '7'){
            $oct=''; $k=0
            while($k -lt 3 -and $i -lt $len -and $content[$i] -ge '0' -and $content[$i] -le '7'){$oct+=$content[$i];$i++;$k++}
            [void]$s.Append([char][Convert]::ToInt32($oct,8))
            continue
          } elseif($nx -eq 'n'){[void]$s.Append("`n")}
          elseif($nx -eq 'r'){[void]$s.Append("`r")}
          elseif($nx -eq 't'){[void]$s.Append("`t")}
          elseif($nx -eq 'b'){[void]$s.Append("`b")}
          elseif($nx -eq 'f'){[void]$s.Append("`f")}
          elseif($nx -eq "`n"){}
          else{[void]$s.Append($nx)}
          $i++
        } elseif($ch -eq ')'){
          $i++; break
        } else {
          [void]$s.Append($ch); $i++
        }
      }
      [void]$sb.Append($s.ToString())
    } elseif($c -eq '<' -and $i+1 -lt $len -and $content[$i+1] -ne '<'){
      $j=$content.IndexOf('>',$i)
      if($j -lt 0){break}
      $hex=$content.Substring($i+1,$j-$i-1) -replace '\s',''
      if($hex.Length % 2 -eq 1){$hex+='0'}
      if($hex -notmatch '^[0-9A-Fa-f]*$'){ $i=$j+1; continue }
      for($k=0;$k -lt $hex.Length;$k+=2){
        try{ [void]$sb.Append([char][Convert]::ToInt32($hex.Substring($k,2),16)) }catch{}
      }
      $i=$j+1
    } elseif($c -eq 'T' -and $i+1 -lt $len -and ($content[$i+1] -eq 'd' -or $content[$i+1] -eq 'D' -or $content[$i+1] -eq 'm' -or $content[$i+1] -eq '*') ){
      [void]$sb.Append("`n"); $i+=2
    } elseif($c -eq 'E' -and $i+2 -lt $len -and $content.Substring($i,3) -eq 'ET '){
      [void]$sb.Append("`n"); $i+=3
    } else { $i++ }
  }
  return $sb.ToString()
}

# find page objects in document order via /Kids
$pages=@()
$rootKids=[regex]::Match($ascii,'/Kids\s*\[(.*?)\]',[System.Text.RegularExpressions.RegexOptions]::Singleline)
function Walk([string]$kids){
  foreach($m in [regex]::Matches($kids,'(\d+)\s+0\s+R')){
    $id=[int]$m.Groups[1].Value
    $b=$objBytes[$id]
    if($b -match '/Type\s*/Pages'){ if($b -match '/Kids\s*\[(.*?)\]'){ Walk $Matches[1] } }
    elseif($b -match '/Type\s*/Page\b'){ $script:pages += $id }
  }
}
# get catalog pages ref, more robust
$cat=[regex]::Match($ascii,'/Type\s*/Catalog.*?/Pages\s+(\d+)\s+0\s+R',[System.Text.RegularExpressions.RegexOptions]::Singleline)
$rootId= if($cat.Success){[int]$cat.Groups[1].Value}else{[int]$rootKids.Groups[1].Value}
if($cat.Success){ $kb=$objBytes[$rootId]; if($kb -match '/Kids\s*\[(.*?)\]'){ Walk $Matches[1] } }
if($pages.Count -eq 0){ foreach($k in $objBytes.Keys){ if($objBytes[$k] -match '/Type\s*/Page\b' -and $objBytes[$k] -notmatch '/Type\s*/Pages'){$pages+=$k} } }

"PageCount: $($pages.Count)"
$out=@()
for($i=0;$i -lt $pages.Count;$i++){
  $pid_=$pages[$i]
  $b=$objBytes[$pid_]
  $csids=@()
  if($b -match '/Contents\s+(\d+)\s+0\s+R'){ $csids=@([int]$Matches[1]) }
  elseif($b -match '/Contents\s*\[(.*?)\]'){ foreach($m in [regex]::Matches($Matches[1],'(\d+)\s+0\s+R')){ $csids+=[int]$m.Groups[1].Value } }
  $txt=''
  foreach($c in $csids){ $txt += (Decode-PDFText (Get-Stream $c)) + "`n" }
  $out += [pscustomobject]@{Page=$i+1; Obj=$pid_; Text=$txt}
}
$out | ForEach-Object { "`n===== PAGE $($_.Page) (obj $($_.Obj)) ====="; ($_.Text -split "`n" | Where-Object { $_.Trim().Length -gt 0 }) -join "`n" } | Set-Content -Encoding UTF8 $OutFile
"written $($out.Count) pages"
