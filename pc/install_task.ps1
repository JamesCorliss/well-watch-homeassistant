# Starts well_bridge.ps1 with Windows, in the background, as your own account.
# Run once from PowerShell opened with "Run as administrator".
# To remove it:  .\install_task.ps1 -Remove
param([switch]$Remove)
$name = 'Well Watch bridge'
$admin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $admin) { Write-Host 'Open PowerShell with "Run as administrator" and try again.'; exit 1 }

if (Get-ScheduledTask -TaskName $name -ErrorAction SilentlyContinue) {
    Stop-ScheduledTask -TaskName $name
    Unregister-ScheduledTask -TaskName $name -Confirm:$false
    Write-Host "Removed the old '$name' task."
}
if ($Remove) { exit 0 }

$script = Join-Path $PSScriptRoot 'well_bridge.ps1'
if (-not (Test-Path (Join-Path $PSScriptRoot 'config.psd1'))) { Write-Host 'Make config.psd1 first (copy config.example.psd1).'; exit 1 }
$action    = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$script`""
$trigger   = New-ScheduledTaskTrigger -AtStartup
$principal = New-ScheduledTaskPrincipal -UserId "$env:USERDOMAIN\$env:USERNAME" -LogonType S4U -RunLevel Limited
$options   = New-ScheduledTaskSettingsSet -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable `
                 -RestartCount 999 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit ([TimeSpan]::Zero)
$null = Register-ScheduledTask -TaskName $name -Action $action -Trigger $trigger -Principal $principal -Settings $options
Start-ScheduledTask -TaskName $name
Start-Sleep -Seconds 15
Write-Host "Task state: $((Get-ScheduledTask -TaskName $name).State)"
Write-Host 'Latest log lines:'
Get-Content (Join-Path $PSScriptRoot 'logs\bridge.log') -Tail 12 -ErrorAction SilentlyContinue
