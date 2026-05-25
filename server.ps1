$port = 8000
$listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::Any, $port)
try {
    $listener.Start()
    Write-Host "Server successfully started on port $port."
    Write-Host "Please open http://localhost:8000/ to test locally."
} catch {
    Write-Host "Failed to start listener. Port $port might already be in use: $_"
    exit
}

while ($true) {
    $client = $null
    try {
        $client = $listener.AcceptTcpClient()
        $stream = $client.GetStream()
        
        # Read request headers (up to 4096 bytes)
        $buffer = [byte[]]::new(4096)
        $bytesRead = $stream.Read($buffer, 0, $buffer.Length)
        if ($bytesRead -gt 0) {
            $requestText = [System.Text.Encoding]::UTF8.GetString($buffer, 0, $bytesRead)
            
            # Parse Request Line (e.g., "GET /index.html HTTP/1.1")
            if ($requestText -match '^([A-Z]+)\s+([^\s\?]+)') {
                $method = $Matches[1]
                $urlPath = $Matches[2]
                
                # Decode URL path (replace %20 with space, etc.)
                $urlPath = [System.Uri]::UnescapeDataString($urlPath)
                
                if ($urlPath -eq "/") {
                    $urlPath = "/index.html"
                }
                
                # Safer path translation: trim leading slashes and replace slash with backslash
                $relative = $urlPath.TrimStart('/').Replace('/', '\')
                $filePath = Join-Path (Get-Location) $relative
                
                if (Test-Path $filePath -PathType Leaf) {
                    $fileBytes = [System.IO.File]::ReadAllBytes($filePath)
                    $ext = [System.IO.Path]::GetExtension($filePath).ToLower()
                    $mime = switch ($ext) {
                        ".html" { "text/html; charset=utf-8" }
                        ".css" { "text/css" }
                        ".js" { "application/javascript" }
                        ".png" { "image/png" }
                        ".jpg" { "image/jpeg" }
                        ".jpeg" { "image/jpeg" }
                        ".mp4" { "video/mp4" }
                        default { "application/octet-stream" }
                    }
                    
                    # Send HTTP 200 OK headers
                    $header = "HTTP/1.1 200 OK`r`nContent-Type: $mime`r`nContent-Length: $($fileBytes.Length)`r`nConnection: close`r`n`r`n"
                    $headerBytes = [System.Text.Encoding]::UTF8.GetBytes($header)
                    $stream.Write($headerBytes, 0, $headerBytes.Length)
                    
                    # Send File content
                    $stream.Write($fileBytes, 0, $fileBytes.Length)
                } else {
                    # HTTP 404
                    $body = "404 Not Found: $urlPath"
                    $bodyBytes = [System.Text.Encoding]::UTF8.GetBytes($body)
                    $header = "HTTP/1.1 404 Not Found`r`nContent-Type: text/plain`r`nContent-Length: $($bodyBytes.Length)`r`nConnection: close`r`n`r`n"
                    $headerBytes = [System.Text.Encoding]::UTF8.GetBytes($header)
                    $stream.Write($headerBytes, 0, $headerBytes.Length)
                    $stream.Write($bodyBytes, 0, $bodyBytes.Length)
                }
            }
        }
        $client.Close()
    } catch {
        Write-Host "Error processing request: $_"
        if ($null -ne $client) { $client.Close() }
    }
}
