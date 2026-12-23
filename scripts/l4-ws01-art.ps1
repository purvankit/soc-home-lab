#Requires -RunAsAdministrator
<#
  L4 prep on WS01, run after l4-ws01.ps1 if Atomic Red Team was blocked by
  Microsoft Defender. Run in an elevated PowerShell (as LAB\adm.it):
    powershell -ExecutionPolicy Bypass -File D:\l4-ws01-art.ps1

  Atomic Red Team ships real attack payloads, so Defender deletes them during
  download. This adds a Defender folder exception for C:\AtomicRedTeam (lab VM
  only, a deliberate and recorded deviation), then installs the tool and its
  atomics. The exception covers stored files; it does not stop Defender acting
  on the attacks at run time. Safe to re-run.
#>
$ErrorActionPreference = 'Continue'
"== WS01 Atomic Red Team install   $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"

# Defender folder exception (lab VM only)
Add-MpPreference -ExclusionPath 'C:\AtomicRedTeam' -ErrorAction SilentlyContinue
$excl = (Get-MpPreference).ExclusionPath
"Defender exclusions now: $($excl -join ', ')"

# Install the tool and the atomics
try {
    IEX (IWR 'https://raw.githubusercontent.com/redcanaryco/invoke-atomicredteam/master/install-atomicredteam.ps1' -UseBasicParsing)
    Install-AtomicRedTeam -getAtomics -Force -ErrorAction Stop
} catch {
    "Install threw: $($_.Exception.Message)"
}

# Verify
$mod  = Test-Path 'C:\AtomicRedTeam\invoke-atomicredteam\Invoke-AtomicRedTeam.psd1'
$atom = Test-Path 'C:\AtomicRedTeam\atomics\T1059.001'
"-- invoke-atomicredteam module present: $mod"
"-- atomics present (T1059.001 folder):  $atom"
if ($mod -and $atom) { "RESULT: OK - Atomic Red Team ready" }
else { "RESULT: still incomplete - tell the operator the lines above" }
"== DONE"
