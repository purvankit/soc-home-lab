#Requires -RunAsAdministrator
<#
  L3: installs Sysmon and the Wazuh agent on DC01 or WS01. Run in an
  elevated PowerShell, from the lab-scripts CD:
    DC01:  D:\l3-install.ps1
    WS01:  powershell -ep bypass D:\l3-install.ps1

  The agent enrols with the manager at 10.10.10.1 (the LabNet gateway, which
  reaches Wazuh on the laptop). The script adds the Sysmon and PowerShell
  Operational channels to ossec.conf. It is safe to run again.
#>
$ErrorActionPreference = 'Stop'
$manager = '10.10.10.1'
$agentDir = "${env:ProgramFiles(x86)}\ossec-agent"
$conf = Join-Path $agentDir 'ossec.conf'

"== $env:COMPUTERNAME  $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
foreach ($f in 'wazuh-agent.msi', 'Sysmon64.exe', 'sysmonconfig.xml') {
    if (-not (Test-Path (Join-Path $PSScriptRoot $f))) { throw "Not on the CD: $f" }
}
foreach ($port in 1514, 1515) {
    $ok = (Test-NetConnection $manager -Port $port -WarningAction SilentlyContinue).TcpTestSucceeded
    "Wazuh port $port reachable: $ok"
    if (-not $ok) { throw "Cannot reach Wazuh on ${manager}:$port. Is Wazuh running on the laptop?" }
}

# --- Sysmon -------------------------------------------------------------------
# Sysmon writes its banner to stderr, so do not stop on stderr output here.
$ErrorActionPreference = 'Continue'
Copy-Item "$PSScriptRoot\sysmonconfig.xml" "$env:windir\sysmonconfig.xml" -Force
Set-ItemProperty "$env:windir\sysmonconfig.xml" -Name IsReadOnly -Value $false
if (Get-Service Sysmon64 -ErrorAction SilentlyContinue) {
    & "$env:windir\Sysmon64.exe" -c "$env:windir\sysmonconfig.xml" *> $null
} else {
    & "$PSScriptRoot\Sysmon64.exe" -accepteula -i "$env:windir\sysmonconfig.xml" *> $null
}
$sysmonExit = $LASTEXITCODE
$ErrorActionPreference = 'Stop'
"Sysmon: $((Get-Service Sysmon64).Status) (exit code $sysmonExit)"

# --- Wazuh agent --------------------------------------------------------------
if (-not (Get-Service WazuhSvc -ErrorAction SilentlyContinue)) {
    $log = "$env:windir\Temp\wazuh-agent-install.log"
    $p = Start-Process msiexec.exe -Wait -PassThru -ArgumentList @(
        '/i', "`"$PSScriptRoot\wazuh-agent.msi`"", '/qn', '/norestart', '/l*v', "`"$log`"",
        "WAZUH_MANAGER=$manager", "WAZUH_REGISTRATION_SERVER=$manager", "WAZUH_AGENT_NAME=$env:COMPUTERNAME")
    if ($p.ExitCode -notin 0, 3010) { throw "Agent install failed, exit code $($p.ExitCode). Log: $log" }
    'Wazuh agent: installed'
} else { 'Wazuh agent: already installed' }

# --- Event channels -----------------------------------------------------------
$xml = [IO.File]::ReadAllText($conf)
$added = $false
foreach ($channel in 'Microsoft-Windows-Sysmon/Operational', 'Microsoft-Windows-PowerShell/Operational') {
    if ($xml -notmatch [regex]::Escape("<location>$channel</location>")) {
        $xml = $xml.TrimEnd() + "`r`n`r`n<ossec_config>`r`n  <localfile>`r`n    <location>$channel</location>`r`n    <log_format>eventchannel</log_format>`r`n  </localfile>`r`n</ossec_config>`r`n"
        $added = $true
    }
}
if ($added) { [IO.File]::WriteAllText($conf, $xml) }
"Channels in ossec.conf: $(([regex]::Matches($xml, '<location>(Microsoft-Windows-(Sysmon|PowerShell)/Operational)</location>') | ForEach-Object { $_.Groups[1].Value }) -join ', ')"

Restart-Service WazuhSvc
$state = "$agentDir\wazuh-agent.state"
$status = 'unknown'
foreach ($i in 1..30) {
    Start-Sleep -Seconds 2
    if ((Test-Path $state) -and ((Get-Content $state -Raw) -match "status='(\w+)'")) { $status = $matches[1] }
    if ($status -eq 'connected') { break }
}
"Wazuh agent service: $((Get-Service WazuhSvc).Status), connection: $status"
if ($status -eq 'connected') { 'RESULT: OK' } else {
    'RESULT: NOT CONNECTED. Last agent log lines:'
    Get-Content "$agentDir\ossec.log" -Tail 8
}
