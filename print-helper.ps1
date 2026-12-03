# Print helper: passes tickets from the web app to network (LAN) receipt printers on port 9100.
$port = 9101
$l = New-Object System.Net.HttpListener
$l.Prefixes.Add("http://localhost:$port/")
try { $l.Start() } catch { Write-Host "Cannot start. Is the helper already open?"; Read-Host "Press Enter"; exit }
Write-Host "Print helper is running (port $port). Leave this window open."
function Reply($rs, $code, $text) {
  $rs.StatusCode = $code
  $b = [Text.Encoding]::UTF8.GetBytes($text)
  $rs.ContentLength64 = $b.Length
  $rs.OutputStream.Write($b, 0, $b.Length)
}
while ($l.IsListening) {
  $c = $l.GetContext(); $rq = $c.Request; $rs = $c.Response
  $rs.Headers.Add("Access-Control-Allow-Origin", "*")
  $rs.Headers.Add("Access-Control-Allow-Headers", "*")
  $rs.Headers.Add("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
  $rs.Headers.Add("Access-Control-Allow-Private-Network", "true")
  try {
    if ($rq.HttpMethod -eq "OPTIONS") { Reply $rs 204 "" }
    elseif ($rq.Url.AbsolutePath -eq "/ping") { Reply $rs 200 "ok" }
    elseif ($rq.Url.AbsolutePath -eq "/print" -and $rq.HttpMethod -eq "POST") {
      $sr = New-Object IO.StreamReader($rq.InputStream, [Text.Encoding]::UTF8)
      $j = $sr.ReadToEnd() | ConvertFrom-Json
      $bytes = [Convert]::FromBase64String($j.data)
      $t = New-Object Net.Sockets.TcpClient
      $ar = $t.BeginConnect($j.ip, [int]$j.port, $null, $null)
      if (-not $ar.AsyncWaitHandle.WaitOne(4000)) { $t.Close(); throw "Cannot reach the printer at $($j.ip)" }
      $t.EndConnect($ar)
      $st = $t.GetStream(); $st.Write($bytes, 0, $bytes.Length); $st.Flush()
      Start-Sleep -Milliseconds 300; $t.Close()
      Write-Host ("Printed to " + $j.ip + " at " + (Get-Date -Format HH:mm:ss))
      Reply $rs 200 "ok"
    } else { Reply $rs 404 "not found" }
  } catch { Reply $rs 500 $_.Exception.Message }
  $rs.Close()
}
