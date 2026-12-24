#Requires -RunAsAdministrator
<#
  L6 active response test, run on DC01 as LAB\Administrator BEFORE the spray:
    D:\l6-watch.ps1

  Read-only. Checks every second for the firewall rules that the Wazuh active
  response adds ("WAZUH ACTIVE RESPONSE BLOCKED IP") and prints the UTC time when
  they appear and when they are removed. Stops after the unblock, or after 15 minutes.
#>
$ErrorActionPreference = 'Stop'
$ruleName = 'WAZUH ACTIVE RESPONSE BLOCKED IP'
$agentDir = "${env:ProgramFiles(x86)}\ossec-agent"
$arLog = "$agentDir\active-response\active-responses.log"

function Get-UtcTime { (Get-Date).ToUniversalTime().ToString('yyyy-MM-dd HH:mm:ss') + ' UTC' }
# netsh is much faster than Get-NetFirewallRule, so the times are more accurate.
function Test-Block {
    netsh.exe advfirewall firewall show rule name="$ruleName" | Out-Null
    $LASTEXITCODE -eq 0
}

"== $env:COMPUTERNAME  $(Get-UtcTime)"
"Wazuh agent: $((Get-Service WazuhSvc).Status)"
Get-NetFirewallProfile | ForEach-Object { "Firewall profile $($_.Name): enabled = $($_.Enabled)" }
"Active network profile: $((Get-NetConnectionProfile).NetworkCategory -join ', ')"
"Block rule present now: $(Test-Block) (False is correct before the test)"
Write-Host 'READY. Start the spray on KALI.' -ForegroundColor Cyan

$blockedAt = $null
$deadline = (Get-Date).AddMinutes(15)
while ((Get-Date) -lt $deadline) {
    $present = Test-Block
    if (-not $blockedAt -and $present) {
        $blockedAt = Get-Date
        Write-Host "BLOCKED    $(Get-UtcTime)" -ForegroundColor Red
        Start-Sleep -Seconds 1   # the inbound rule is added first, then the outbound rule
        foreach ($r in Get-NetFirewallRule -DisplayName $ruleName) {
            "  $($r.Direction) $($r.Action) remote $(($r | Get-NetFirewallAddressFilter).RemoteAddress) enabled=$($r.Enabled)"
        }
    }
    elseif ($blockedAt -and -not $present) {
        Write-Host "UNBLOCKED  $(Get-UtcTime)" -ForegroundColor Green
        "  Block time: $([int]((Get-Date) - $blockedAt).TotalSeconds) s"
        break
    }
    Start-Sleep -Seconds 1
}
if (-not $blockedAt) { Write-Host 'NO BLOCK in 15 minutes.' -ForegroundColor Yellow }

'== Last lines of active-responses.log'
if (Test-Path $arLog) {
    Get-Content $arLog -Tail 8 | ForEach-Object { $_.Substring(0, [Math]::Min(150, $_.Length)) }
} else { 'No log file.' }
