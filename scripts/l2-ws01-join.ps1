#Requires -RunAsAdministrator
<#
  L2 step 5, run on WS01 as the local admin (vboxuser), in an elevated
  PowerShell:
    powershell -ExecutionPolicy Bypass -File D:\l2-ws01-join.ps1

  Sets WS01's static address (10.10.10.20/24, gateway 10.10.10.1,
  DNS 10.10.10.10 = DC01), checks that the domain is reachable, then joins
  lab.local into OU "Lab Workstations" using adm.it (password from
  lab-secrets.ps1 on the lab-scripts CD) and restarts.
#>
param([string]$SecretsPath = (Join-Path $PSScriptRoot 'lab-secrets.ps1'))
$ErrorActionPreference = 'Stop'

$nic = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
if (-not $nic) { throw 'No network adapter is up' }
"Adapter: $($nic.Name)"

# --- Static IPv4 ----------------------------------------------------------------
$current = Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4 -ErrorAction SilentlyContinue
if ($current.IPAddress -contains '10.10.10.20') { 'IP 10.10.10.20 already set' }
else {
    Set-NetIPInterface -InterfaceIndex $nic.ifIndex -Dhcp Disabled
    $current | Remove-NetIPAddress -Confirm:$false -ErrorAction SilentlyContinue
    Get-NetRoute -InterfaceIndex $nic.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue |
        Remove-NetRoute -Confirm:$false -ErrorAction SilentlyContinue
    New-NetIPAddress -InterfaceIndex $nic.ifIndex -IPAddress 10.10.10.20 -PrefixLength 24 -DefaultGateway 10.10.10.1 | Out-Null
    'IP set: 10.10.10.20/24, gateway 10.10.10.1'
}
Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses 10.10.10.10
Clear-DnsClientCache
'DNS set: 10.10.10.10'
Start-Sleep -Seconds 5

# --- Can we see the domain? -----------------------------------------------------
$srv = Resolve-DnsName '_ldap._tcp.dc._msdcs.lab.local' -Type SRV -ErrorAction Stop | Where-Object Type -eq 'SRV'
"Domain controller found via DNS: $($srv.NameTarget -join ', ')"
foreach ($port in 53, 88, 389, 445) {
    $ok = (Test-NetConnection 10.10.10.10 -Port $port -WarningAction SilentlyContinue).TcpTestSucceeded
    "DC01 port $port reachable: $ok"
    if (-not $ok) { throw "DC01 port $port is not reachable" }
}

# --- Join ---------------------------------------------------------------------
$cs = Get-CimInstance Win32_ComputerSystem
if ($cs.PartOfDomain -and $cs.Domain -eq 'lab.local') { "Already joined to lab.local as $($cs.Name)"; return }
if (-not (Test-Path $SecretsPath)) { throw "Secrets file not found: $SecretsPath" }
. $SecretsPath
$cred = New-Object System.Management.Automation.PSCredential('LAB\adm.it', (ConvertTo-SecureString $LabPasswords['adm.it'] -AsPlainText -Force))
"Joining lab.local as $($cs.Name) (OU=Lab Workstations); WS01 restarts when done..."
Add-Computer -DomainName 'lab.local' -Credential $cred -OUPath 'OU=Lab Workstations,DC=lab,DC=local' -Restart -Force
