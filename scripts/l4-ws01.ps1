#Requires -RunAsAdministrator
<#
  L4 prep on WS01. Run in an elevated PowerShell (as LAB\adm.it):
    powershell -ExecutionPolicy Bypass -File D:\l4-ws01.ps1

  1. Pulls the updated Lab Audit Policy (adds "Other Object Access Events",
     so event 4698 "scheduled task created" is logged -> scenario 7).
  2. Re-applies Sysmon with the updated config (logs event 10 access to
     LSASS -> scenario 8).
  3. Installs Atomic Red Team (needed for scenarios 5 and 8). This downloads
     from the internet, which LabNet allows.
  Run DC01's audit fix first (D:\l2-go.ps1 gpo), then this. Safe to re-run.
#>
$ErrorActionPreference = 'Continue'
"== WS01 L4 prep   $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"

# 1. Pull the updated audit policy from the domain
gpupdate /force | Out-Null

# 2. Re-apply Sysmon with the updated configuration
Copy-Item "$PSScriptRoot\sysmonconfig.xml" "$env:windir\sysmonconfig.xml" -Force
Set-ItemProperty "$env:windir\sysmonconfig.xml" -Name IsReadOnly -Value $false
& "$env:windir\Sysmon64.exe" -c "$env:windir\sysmonconfig.xml" *> $null

# -- Verify the two fixes
"-- Audit 'Other Object Access Events' (want Success):"
(auditpol /get /subcategory:"Other Object Access Events") | Select-String 'Other Object'
$lsass = Select-String -Path "$env:windir\sysmonconfig.xml" -Pattern 'lsass.exe' -Quiet
"-- Sysmon LSASS rule present: $lsass"
"-- Sysmon service:            $((Get-Service Sysmon64).Status)"

# 3. Atomic Red Team (internet download; can take a few minutes)
"== Installing Atomic Red Team ..."
try {
    IEX (IWR 'https://raw.githubusercontent.com/redcanaryco/invoke-atomicredteam/master/install-atomicredteam.ps1' -UseBasicParsing)
    Install-AtomicRedTeam -getAtomics -Force -ErrorAction Stop
    $art = Test-Path 'C:\AtomicRedTeam\atomics'
    "Atomic Red Team installed: $art"
} catch {
    "Atomic Red Team: FAILED - $($_.Exception.Message)"
    "  (If Microsoft Defender blocked it, tell the operator; do not disable Defender yet.)"
}
"== DONE"
