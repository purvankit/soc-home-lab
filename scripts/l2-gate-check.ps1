#Requires -RunAsAdministrator
<#
  L2 gate check. Run on DC01 and on WS01 in an elevated PowerShell:
    powershell -ExecutionPolicy Bypass -File D:\l2-gate-check.ps1
  Screenshot the output into docs/evidence/L2/.

  On WS01: sign in as a domain user (e.g. LAB\alice.it), then open
  PowerShell with "Run as administrator" and give LAB\adm.it at the UAC
  prompt. The script shows the signed-in user, the domain, the applied
  computer GPOs (gpresult) and the audit policy (auditpol).
#>
$ErrorActionPreference = 'Continue'
function Write-Section($t) { Write-Host ''; Write-Host "== $t" -ForegroundColor Cyan }

$cs = Get-CimInstance Win32_ComputerSystem
Write-Section "Machine: $($cs.Name)   Domain: $($cs.Domain)   $(Get-Date -Format 'yyyy-MM-dd HH:mm')"
"Signed-in (console) user: $($cs.UserName)"
"This window runs as:      $(whoami)"

if ($cs.DomainRole -ge 4) {
    # ---------------- Domain controller ----------------
    Write-Section 'Get-ADDomain'
    Get-ADDomain | Format-List DNSRoot, NetBIOSName, DomainMode, Forest
    Write-Section 'Lab users'
    Get-ADUser -SearchBase "OU=Lab Users,$((Get-ADDomain).DistinguishedName)" -Filter * -Properties MemberOf |
        Sort-Object SamAccountName |
        Format-Table SamAccountName, Enabled,
            @{ n = 'Groups'; e = { ($_.MemberOf | ForEach-Object { ($_ -split ',')[0] -replace '^CN=' }) -join ', ' } } -AutoSize
    Write-Section 'Groups'
    foreach ($g in 'IT', 'Finance', 'Domain Admins') {
        "{0,-14} {1}" -f $g, ((Get-ADGroupMember $g | ForEach-Object SamAccountName | Sort-Object) -join ', ')
    }
    Write-Section 'Accounts with an SPN (Kerberoastable)'
    Get-ADUser -Filter 'ServicePrincipalName -like "*"' -Properties ServicePrincipalNames |
        Where-Object SamAccountName -ne 'krbtgt' |
        Format-Table SamAccountName, @{ n = 'SPN'; e = { $_.ServicePrincipalNames -join ', ' } } -AutoSize
    Write-Section 'GPO links for Lab Audit Policy'
    $d = Get-ADDomain
    foreach ($t in $d.DistinguishedName, $d.DomainControllersContainer) {
        $l = (Get-GPInheritance -Target $t).GpoLinks | Where-Object DisplayName -eq 'Lab Audit Policy'
        "{0,-40} linked: {1}  enabled: {2}  order: {3}" -f $t, [bool]$l, $l.Enabled, $l.Order
    }
    Write-Section 'Computers'
    Get-ADComputer -Filter * | Format-Table Name, DistinguishedName -AutoSize
} else {
    # ---------------- Workstation ----------------
    Write-Section 'gpresult /r /scope computer: applied GPOs'
    $gp = gpresult /r /scope computer
    $i = [array]::FindIndex([string[]]$gp, [Predicate[string]]{ param($s) $s -match 'Applied Group Policy Objects' })
    if ($i -ge 0) { $gp[$i..([math]::Min($i + 8, $gp.Count - 1))] } else { $gp }
}

Write-Section 'auditpol (lab subcategories)'
auditpol /get /subcategory:"Credential Validation,Kerberos Authentication Service,Kerberos Service Ticket Operations,User Account Management,Security Group Management,Process Creation,Logon,Logoff,Account Lockout,Special Logon"
Write-Section 'Policy registry values'
'4688 command line:     ' + (Get-ItemProperty 'HKLM:\Software\Microsoft\Windows\CurrentVersion\Policies\System\Audit' -ErrorAction SilentlyContinue).ProcessCreationIncludeCmdLine_Enabled
'Script-block logging:  ' + (Get-ItemProperty 'HKLM:\Software\Policies\Microsoft\Windows\PowerShell\ScriptBlockLogging' -ErrorAction SilentlyContinue).EnableScriptBlockLogging
