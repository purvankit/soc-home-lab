#Requires -RunAsAdministrator
<#
  L2 step 3, run on DC01 as LAB\Administrator:
    powershell -ExecutionPolicy Bypass -File D:\l2-audit-gpo.ps1

  Creates the GPO "Lab Audit Policy" and links it to the domain root and to
  the Domain Controllers OU (link order 1 there, so it wins over the Default
  Domain Controllers Policy). It contains:
    - Advanced audit policy (audit.csv in SYSVOL): logon/logoff, account
      lockout, special logon, credential validation, Kerberos authentication
      and service tickets, user and security-group management, process creation,
      other object access (event 4698, scheduled task created)
    - "Include command line in process creation events" (event 4688)
    - PowerShell script-block logging (event 4104)
  Safe to run more than once.
#>
$ErrorActionPreference = 'Stop'
Import-Module GroupPolicy, ActiveDirectory

$name   = 'Lab Audit Policy'
$domain = Get-ADDomain

# Subcategory name (as auditpol lists it) -> 1 = Success, 2 = Failure, 3 = both
$audit = [ordered]@{
    'Credential Validation'              = 3
    'Kerberos Authentication Service'    = 3
    'Kerberos Service Ticket Operations' = 3
    'User Account Management'            = 3
    'Security Group Management'          = 3
    'Process Creation'                   = 1
    'Logon'                              = 3
    'Logoff'                             = 1
    'Account Lockout'                    = 3
    'Special Logon'                      = 1
    'Other Object Access Events'         = 1
}
$inclusion = @{ 1 = 'Success'; 2 = 'Failure'; 3 = 'Success and Failure' }

# Look up subcategory GUIDs from auditpol itself instead of hard-coding them
$guids = @{}
foreach ($line in (auditpol /list /subcategory:* /v)) {
    if ($line -match '^\s+(.+?)\s+(\{[0-9A-Fa-f-]{36}\})\s*$') { $guids[$Matches[1].Trim()] = $Matches[2].ToLower() }
}
foreach ($k in $audit.Keys) { if (-not $guids.ContainsKey($k)) { throw "auditpol does not list subcategory '$k'" } }

# --- GPO -----------------------------------------------------------------------
$gpo = Get-GPO -Name $name -ErrorAction SilentlyContinue
if ($gpo) { "GPO exists:  $name" }
else {
    $gpo = New-GPO -Name $name -Comment 'SOC lab: advanced audit policy, 4688 command line, PowerShell script-block logging'
    "GPO created: $name"
}
$gpoGuid = $gpo.Id.ToString('B').ToUpper()

# --- Registry-based settings (these also bump the GPO version) ---------------
Set-GPRegistryValue -Name $name -Key 'HKLM\Software\Microsoft\Windows\CurrentVersion\Policies\System\Audit' `
    -ValueName 'ProcessCreationIncludeCmdLine_Enabled' -Type DWord -Value 1 | Out-Null
Set-GPRegistryValue -Name $name -Key 'HKLM\Software\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging' `
    -ValueName 'EnableScriptBlockLogging' -Type DWord -Value 1 | Out-Null
'Registry settings: 4688 command line = on, PowerShell script-block logging = on'

# --- Advanced audit policy: audit.csv in SYSVOL ---------------------------------
$sysvol   = "\\$($domain.DNSRoot)\SYSVOL\$($domain.DNSRoot)\Policies\$gpoGuid"
$auditDir = Join-Path $sysvol 'Machine\Microsoft\Windows NT\Audit'
New-Item -ItemType Directory -Force -Path $auditDir | Out-Null
$csv = @('Machine Name,Policy Target,Subcategory,Subcategory GUID,Inclusion Setting,Exclusion Setting,Setting Value')
foreach ($k in $audit.Keys) {
    $v = $audit[$k]
    $csv += ",System,Audit $k,$($guids[$k]),$($inclusion[$v]),,$v"
}
Set-Content -Path (Join-Path $auditDir 'audit.csv') -Value $csv -Encoding ASCII
"audit.csv written with $($audit.Count) subcategories"

# --- Tell clients the GPO has audit settings, then bump the version -----------
$gpoDN = "CN=$gpoGuid,CN=Policies,CN=System,$($domain.DistinguishedName)"
$obj   = Get-ADObject -Identity $gpoDN -Properties gPCMachineExtensionNames, versionNumber
$ext   = [string]$obj.gPCMachineExtensionNames
$auditCse = '[{F3CCC681-B74C-4060-9F26-CD84525DCA2A}{0F3F3735-573D-9804-99E4-AB2A69BA5FD4}]'
if ($ext -notmatch 'F3CCC681-B74C-4060-9F26-CD84525DCA2A') {
    $entries = @([regex]::Matches($ext, '\[[^\]]+\]') | ForEach-Object { $_.Value }) + $auditCse
    $ext = -join ($entries | Sort-Object)
}
$newVersion = [int]$obj.versionNumber + 1
Set-ADObject -Identity $gpoDN -Replace @{ gPCMachineExtensionNames = $ext; versionNumber = $newVersion }
$gptIni = Join-Path $sysvol 'GPT.INI'
$ini = Get-Content $gptIni
if ($ini -match '^Version=') { $ini = $ini -replace '^Version=\d+', "Version=$newVersion" } else { $ini += "Version=$newVersion" }
Set-Content -Path $gptIni -Value $ini -Encoding ASCII
"GPO version now $newVersion; machine extensions: $ext"

# --- Links --------------------------------------------------------------------
$targets = @(
    @{ Dn = $domain.DistinguishedName;         Order = $null }
    @{ Dn = $domain.DomainControllersContainer; Order = 1 }
)
foreach ($t in $targets) {
    $links = (Get-GPInheritance -Target $t.Dn).GpoLinks
    if ($links.DisplayName -contains $name) { "Already linked: $($t.Dn)" }
    else {
        if ($t.Order) { New-GPLink -Name $name -Target $t.Dn -LinkEnabled Yes -Order $t.Order | Out-Null }
        else          { New-GPLink -Name $name -Target $t.Dn -LinkEnabled Yes | Out-Null }
        "Linked to:      $($t.Dn)"
    }
}

# --- Apply on DC01 now and show the result ------------------------------------
Write-Host ''
Write-Host '== gpupdate /force on DC01' -ForegroundColor Cyan
gpupdate /force | Out-Null
Write-Host '== auditpol on DC01 (the lab subcategories)' -ForegroundColor Cyan
auditpol /get /subcategory:"$((@($audit.Keys)) -join ',')"
Write-Host '== Registry values on DC01' -ForegroundColor Cyan
'4688 command line:     ' + (Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System\Audit' -ErrorAction SilentlyContinue).ProcessCreationIncludeCmdLine_Enabled
'Script-block logging:  ' + (Get-ItemProperty 'HKLM:\Software\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging' -ErrorAction SilentlyContinue).EnableScriptBlockLogging
