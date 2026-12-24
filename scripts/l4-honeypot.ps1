#Requires -RunAsAdministrator
<#
  Scenario 3 honeypot, run on DC01 as LAB\Administrator:
    D:\l2-go.ps1 honey

  Creates the decoy service account svc-honey with an SPN that no real service uses.
  Any Kerberos ticket request (event 4769) for it is suspicious: Wazuh rule 100102.
  Needs no secrets file and changes no other account. Safe to run more than once.
  The last step requests one ordinary ticket for the decoy to test the rule.
#>
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

$name = 'svc-honey'
$spn  = 'MSSQLSvc/dc01.lab.local:14330'
$domain = Get-ADDomain

if (Get-ADUser -Filter "SamAccountName -eq '$name'") {
    "User exists:    $name"
} else {
    # Random password: used once here, never shown or stored.
    $bytes = New-Object byte[] 32
    $rng = [Security.Cryptography.RandomNumberGenerator]::Create()
    $rng.GetBytes($bytes)
    $rng.Dispose()
    $pw = ConvertTo-SecureString ('aA1!' + [Convert]::ToBase64String($bytes)) -AsPlainText -Force
    New-ADUser -Name $name -SamAccountName $name -UserPrincipalName "$name@$($domain.DNSRoot)" `
        -DisplayName 'SQL Reporting (do not use)' `
        -Description 'Honeypot. Any Kerberos ticket request for this account is suspicious.' `
        -Path "OU=Lab Users,$($domain.DistinguishedName)" `
        -AccountPassword $pw -Enabled $true -PasswordNeverExpires $true
    "User created:   $name"
}

$user = Get-ADUser -Identity $name -Properties ServicePrincipalNames
if ($user.ServicePrincipalNames -contains $spn) { "SPN exists:     $spn" }
else { Set-ADUser -Identity $name -ServicePrincipalNames @{ Add = $spn }; "SPN added:      $spn" }

Write-Host ''
Write-Host '== Check' -ForegroundColor Cyan
Get-ADUser -Identity $name -Properties ServicePrincipalNames |
    Format-List SamAccountName, Enabled, @{ n = 'SPN'; e = { $_.ServicePrincipalNames -join ', ' } }

Write-Host '== Rule test: one ordinary ticket request' -ForegroundColor Cyan
klist.exe get $spn
if ($LASTEXITCODE -eq 0) { Write-Host 'DONE: ticket granted. Rule 100102 must fire.' -ForegroundColor Green }
else { Write-Host "Ticket request failed (klist exit code $LASTEXITCODE)." -ForegroundColor Yellow }
