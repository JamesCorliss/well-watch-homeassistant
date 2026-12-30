# Reads an Eno Scientific Well Watch display on a serial port and passes each
# reading to Home Assistant. All filtering is done in Home Assistant
# (homeassistant/packages/well_watch.yaml).
# Runs on the PowerShell that comes with Windows. Nothing to install.
# Settings are in config.psd1, next to this file. Copy config.example.psd1 to start.
param([string]$Config = (Join-Path $PSScriptRoot 'config.psd1'))

if (-not (Test-Path $Config)) { Write-Host "No settings file at $Config. Copy config.example.psd1 to config.psd1 and edit it."; exit 1 }
$settings = Import-PowerShellDataFile $Config
function Get-Setting([string]$Name, $Default) { if ($settings.ContainsKey($Name) -and "$($settings[$Name])" -ne '') { $settings[$Name] } else { $Default } }
$Port         = Get-Setting 'Port' 'COM1'
$Baud         = [int](Get-Setting 'Baud' 19200)
$HaUrl        = Get-Setting 'HaUrl' 'http://homeassistant.local:8123'
$WebhookId    = Get-Setting 'WebhookId' ''
$PollSeconds  = [int](Get-Setting 'PollSeconds' 2)
$SendS1       = [bool](Get-Setting 'SendS1' $false)
$LogDir       = Get-Setting 'LogDir' (Join-Path $PSScriptRoot 'logs')
$KeepDays     = [int](Get-Setting 'KeepDays' 14)
$QuietSeconds = [int](Get-Setting 'QuietSeconds' 60)
$StuckSeconds = [int](Get-Setting 'StuckSeconds' 300)
if (-not $WebhookId -or $WebhookId -like 'CHANGE*') { Write-Host "Set WebhookId in $Config first."; exit 1 }
$Hook = "$($HaUrl.TrimEnd('/'))/api/webhook/$WebhookId"
$ProgressPreference = 'SilentlyContinue'
$null = New-Item -ItemType Directory -Force -Path $LogDir

function Write-Log([string]$Text) {
    $line = '{0:yyyy-MM-dd HH:mm:ss}  {1}' -f (Get-Date), $Text
    Write-Host $line
    Add-Content -Path (Join-Path $LogDir 'bridge.log') -Value $line
}

# One raw file per day, so a noisy spell can be looked at later.
function Save-Raw([string]$Text) {
    $file = Join-Path $LogDir ('raw-{0:yyyy-MM-dd}.txt' -f (Get-Date))
    if (-not (Test-Path $file)) {
        Get-ChildItem $LogDir -Filter 'raw-*.txt' |
            Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-$KeepDays) } | Remove-Item
        $log = Get-Item (Join-Path $LogDir 'bridge.log') -ErrorAction SilentlyContinue
        if ($log -and $log.Length -gt 5MB) { Move-Item $log.FullName "$($log.FullName).old" -Force }
    }
    Add-Content -Path $file -Value ('{0:HH:mm:ss.f}  {1}' -f (Get-Date), $Text)
}

$haUp = $null
function Send-Line([string]$Text) {
    try {
        $body = @{ raw = $Text } | ConvertTo-Json -Compress
        $null = Invoke-WebRequest -Uri $Hook -Method Post -Body $body -ContentType 'application/json' -TimeoutSec 5 -UseBasicParsing
        if ($script:haUp -ne $true) { Write-Log "Sending to Home Assistant at $HaUrl"; $script:haUp = $true }
        return $true
    } catch {
        if ($script:haUp -ne $false) { Write-Log "Cannot reach Home Assistant: $($_.Exception.Message)"; $script:haUp = $false }
        return $false
    }
}

Write-Log "Starting: $Port at $Baud baud"
$portOk = $null
$asked1 = $false
while ($true) {
    $serial = $null
    try {
        $serial = New-Object System.IO.Ports.SerialPort $Port, $Baud, 'None', 8, 'One'
        $serial.WriteTimeout = 2000
        $serial.Open()
        # Some adapters and isolators take their power from these two lines.
        try { $serial.DtrEnable = $true; $serial.RtsEnable = $true } catch { }
        Start-Sleep -Milliseconds 500
        # Once per start: list the monitor's settings ("?" only reads them).
        if (-not $asked1) {
            $asked1 = $true
            $serial.DiscardInBuffer()
            $serial.Write("?`r")
            Start-Sleep -Seconds 4
            Write-Log 'Well monitor settings:'
            $reply = $serial.ReadExisting() -split '[\r\n]+' | Where-Object { $_.Trim() }
            if ($reply) { foreach ($l in $reply) { Write-Log "   $($l.Trim())" } } else { Write-Log '   (no answer)' }
        }
        if ($portOk -ne $true) { Write-Log "Opened $Port"; $portOk = $true }
        # A plain Return fetches the current reading. "s1" (serial data on) is only
        # sent if SendS1 is set: see "Readings that freeze" in the README.
        if ($SendS1) { $serial.Write("s1`r") }
        Start-Sleep -Milliseconds 500
        $polled = Get-Date
        $depth = ''
        $moved = Get-Date
        $stuck = $false
        $buffer = ''
        $lastData = Get-Date
        $told = $lastData
        $quiet = $false
        while ($true) {
            Start-Sleep -Milliseconds 200
            $buffer += $serial.ReadExisting()
            # A reading starts with the date and ends at "Ft" or the end of the line.
            $found = [regex]::Matches($buffer, '\d{4}/\d\d/\d\d[^\r\n]*?(?:Ft|(?=[\r\n]))')
            if ($found.Count -gt 0) {
                $end = $found[$found.Count - 1]
                $buffer = $buffer.Substring($end.Index + $end.Length)
                $lastData = Get-Date
                if ($quiet) { Write-Log 'The well monitor is answering again'; $quiet = $false }
                foreach ($m in $found) { Save-Raw $m.Value }
                if ($end.Value -match '(-?[\d.]+)\s*Ft$' -and $Matches[1] -ne $depth) {
                    $depth = $Matches[1]
                    $moved = Get-Date
                    if ($stuck) { Write-Log "The depth is changing again: $depth ft"; $stuck = $false }
                }
                foreach ($m in $found) { if (-not (Send-Line $m.Value)) { break } }
            }
            if ($buffer.Length -gt 2000) { $buffer = $buffer.Substring($buffer.Length - 200) }
            $now = Get-Date
            if (($now - $polled).TotalSeconds -ge $PollSeconds) { $serial.Write("`r"); $polled = $now }
            # Same reading for a long time.
            if (($now - $moved).TotalSeconds -gt $StuckSeconds) {
                if (-not $stuck) { Write-Log "Depth has not changed from $depth ft for $StuckSeconds seconds"; $stuck = $true }
                if ($SendS1) { $serial.Write("s1`r") }
                $moved = $now
            }
            if (($now - $lastData).TotalSeconds -gt $QuietSeconds -and ($now - $told).TotalSeconds -gt $QuietSeconds) {
                if (-not $quiet) { Write-Log "No answer from the well monitor for $QuietSeconds seconds"; $quiet = $true }
                $null = Send-Line 'NO DATA'    # tells Home Assistant the PC is fine but the monitor is silent
                if ($SendS1) { $serial.Write("s1`r") }
                $told = $now
            }
        }
    } catch {
        if ($portOk -ne $false) { Write-Log "Serial problem, retrying every 10 seconds: $($_.Exception.Message)"; $portOk = $false }
    } finally {
        if ($serial) { try { $serial.Close(); $serial.Dispose() } catch { } }
    }
    Start-Sleep -Seconds 10
}
