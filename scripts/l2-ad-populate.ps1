#Requires -RunAsAdministrator
<#
  L2 step 2, run on DC01 as LAB\Administrator:
    powershell -ExecutionPolicy Bypass -File D:\l2-ad-populate.ps1

  Creates the lab's OUs, groups, users, extra domain admin and the
  Kerberoastable service account. Passwords are NOT in this script: they
  come from lab-secrets.ps1, which lives only on the lab-scripts virtual CD
  and on the host (never in the repo).
  Safe to run more than once: existing objects are kept and passwords reset.
#>
param([string]$SecretsPath = (Join-Path $PSScriptRoot 'lab-secrets.ps1'))
$ErrorActionPreference = 'Stop'
Import-Module ActiveDirectory

if (-not (Test-Path $SecretsPath)) { throw "Secrets file not found: $SecretsPath" }
. $SecretsPath   # defines $LabPasswords: samAccountName -> password

$domain = Get-ADDomain
$dn     = $domain.DistinguishedName

# --- OUs ---------------------------------------------------------------------
foreach ($ou in 'Lab Users', 'Lab Groups', 'Lab Servers', 'Lab Workstations') {
    if (Get-ADOrganizationalUnit -Filter "Name -eq '$ou'" -SearchBase $dn -SearchScope OneLevel) {
        "OU exists:      $ou"
    } else {
        New-ADOrganizationalUnit -Name $ou -Path $dn -ProtectedFromAccidentalDeletion $true
        "OU created:     $ou"
    }
}
$usersOU  = "OU=Lab Users,$dn"
$groupsOU = "OU=Lab Groups,$dn"

# --- Groups ------------------------------------------------------------------
foreach ($g in 'IT', 'Finance') {
    if (Get-ADGroup -Filter "Name -eq '$g'") { "Group exists:   $g" }
    else { New-ADGroup -Name $g -GroupScope Global -GroupCategory Security -Path $groupsOU; "Group created:  $g" }
}

# --- Users -------------------------------------------------------------------
$users = @(
    @{ Sam = 'alice.it';  Given = 'Alice'; Sur = 'Rao';     Title = 'IT support';                 Groups = @('IT') }
    @{ Sam = 'bob.it';    Given = 'Bob';   Sur = 'Mehta';   Title = 'IT support';                 Groups = @('IT') }
    @{ Sam = 'carol.fin'; Given = 'Carol'; Sur = 'Shah';    Title = 'Accountant';                 Groups = @('Finance') }
    @{ Sam = 'dave.fin';  Given = 'Dave';  Sur = 'Iyer';    Title = 'Accountant';                 Groups = @('Finance') }
    @{ Sam = 'erin.fin';  Given = 'Erin';  Sur = 'Nair';    Title = 'Finance intern';             Groups = @('Finance') }
    @{ Sam = 'adm.it';    Given = 'Admin'; Sur = 'IT';      Title = 'Extra domain admin';         Groups = @('IT', 'Domain Admins') }
    @{ Sam = 'svc-sql';   Given = 'SQL';   Sur = 'Service'; Title = 'SQL service account (SPN)';  Groups = @() }
)

foreach ($u in $users) {
    if (-not $LabPasswords.ContainsKey($u.Sam)) { throw "No password for $($u.Sam) in $SecretsPath" }
    $pw = ConvertTo-SecureString $LabPasswords[$u.Sam] -AsPlainText -Force
    if (Get-ADUser -Filter "SamAccountName -eq '$($u.Sam)'") {
        Set-ADAccountPassword -Identity $u.Sam -Reset -NewPassword $pw
        Set-ADUser -Identity $u.Sam -Enabled $true -PasswordNeverExpires $true
        "User exists:    $($u.Sam) (password reset)"
    } else {
        New-ADUser -Name $u.Sam -SamAccountName $u.Sam -UserPrincipalName "$($u.Sam)@$($domain.DNSRoot)" `
            -GivenName $u.Given -Surname $u.Sur -DisplayName "$($u.Given) $($u.Sur)" -Title $u.Title `
            -Path $usersOU -AccountPassword $pw -Enabled $true -PasswordNeverExpires $true
        "User created:   $($u.Sam)"
    }
    foreach ($g in $u.Groups) {
        $members = @(Get-ADGroupMember -Identity $g | ForEach-Object SamAccountName)
        if ($members -notcontains $u.Sam) { Add-ADGroupMember -Identity $g -Members $u.Sam; "  added to $g" }
    }
}

# --- SPN for Kerberoasting --------------------------------------------------
$spn  = 'MSSQLSvc/dc01.lab.local:1433'
$svc  = Get-ADUser -Identity 'svc-sql' -Properties ServicePrincipalNames
if ($svc.ServicePrincipalNames -contains $spn) { "SPN exists:     $spn" }
else { Set-ADUser -Identity 'svc-sql' -ServicePrincipalNames @{ Add = $spn }; "SPN added:      $spn" }

# --- Summary ------------------------------------------------------------------
Write-Host ''
Write-Host '== Summary' -ForegroundColor Cyan
Get-ADUser -SearchBase $usersOU -Filter * -Properties Title, MemberOf, ServicePrincipalNames |
    Sort-Object SamAccountName |
    Format-Table SamAccountName, Enabled, Title,
        @{ n = 'Groups'; e = { ($_.MemberOf | ForEach-Object { ($_ -split ',')[0] -replace '^CN=' }) -join ', ' } },
        @{ n = 'SPN';    e = { $_.ServicePrincipalNames -join ', ' } } -AutoSize
