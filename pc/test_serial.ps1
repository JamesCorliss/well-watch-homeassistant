# Shows what the well monitor sends, to find the right serial settings.
# Close any other program that uses the port first, including well_bridge.ps1. Takes about a minute.
# It sends a plain Return and "s1" (serial data on) at each speed.
param([string]$Port = 'COM1')
Write-Host "This PC: $env:COMPUTERNAME"
Write-Host "Serial ports here: $(([System.IO.Ports.SerialPort]::GetPortNames() | Sort-Object -Unique) -join ', ')"
$hit = $false
foreach ($baud in 19200, 9600, 38400, 57600, 4800, 2400) {
    foreach ($lines in $true, $false) {
        $sp = New-Object System.IO.Ports.SerialPort $Port, $baud, 'None', 8, 'One'
        $sp.WriteTimeout = 2000
        try {
            $sp.Open()
            try { $sp.DtrEnable = $lines; $sp.RtsEnable = $lines } catch { }
            Start-Sleep -Milliseconds 1500
            $sp.Write("`r"); Start-Sleep -Milliseconds 1200
            $sp.Write("s1`r"); Start-Sleep -Milliseconds 2300
            $got = $sp.ReadExisting()
        } catch {
            Write-Host "Problem with ${Port}: $($_.Exception.Message)"
            $got = $null
        } finally { try { $sp.Close(); $sp.Dispose() } catch { } }
        if ($null -eq $got) { return }
        $shown = $got -replace "`r", '\r' -replace "`n", '\n' -replace '[^\x20-\x7E]', '?'
        if ($shown.Length -gt 200) { $shown = $shown.Substring(0, 200) }
        Write-Host ("{0,6} baud, DTR/RTS {1,-3}: {2,4} characters  {3}" -f $baud, $(if ($lines) { 'on' } else { 'off' }), $got.Length, $shown)
        if ($got -match '\d\s*Ft') { $hit = $true; break }
        Start-Sleep -Milliseconds 300
    }
    if ($hit) { break }
}
if ($hit) { Write-Host 'FOUND: the last line above shows the settings that work.' }
else { Write-Host 'No readings found on this port.' }
