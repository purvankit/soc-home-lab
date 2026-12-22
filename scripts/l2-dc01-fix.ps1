#Requires -RunAsAdministrator
<#
  L2 step 1, run on DC01 as LAB\Administrator:
    powershell -ExecutionPolicy Bypass -File D:\l2-dc01-fix.ps1

  - Shows the current state (name, IP, DNS, AD domain, DC).
  - Points DC01's own DNS client at itself (127.0.0.1) and forwards
    internet names to 1.1.1.1. A DC that uses 1.1.1.1 as its DNS server
    cannot register its SRV records, so WS01 could not join the domain.
  - Checks that lab.local SRV records and internet names resolve.
  - Activates the Windows Server evaluation if it is not active yet.
  Safe to run more than once.
#>
$ErrorActionPreference = 'Continue'
function Write-Section($t) { Write-Host ''; Write-Host "== $t" -ForegroundColor Cyan }

Write-Section 'Identity'
$cs = Get-CimInstance Win32_ComputerSystem
"Computer: $($cs.Name)   Domain: $($cs.Domain)   Role: $($cs.DomainRole) (5 = primary DC)"
(Get-CimInstance Win32_OperatingSystem).Caption

Write-Section 'Network'
$nic = Get-NetAdapter | Where-Object Status -eq 'Up' | Select-Object -First 1
$ip  = Get-NetIPAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4
"Adapter: $($nic.Name)   IPv4: $($ip.IPAddress)/$($ip.PrefixLength)"
"Gateway: " + ((Get-NetRoute -InterfaceIndex $nic.ifIndex -DestinationPrefix '0.0.0.0/0' -ErrorAction SilentlyContinue).NextHop -join ', ')
"DNS servers before: " + ((Get-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4).ServerAddresses -join ', ')

Write-Section 'Fix DNS: client -> 127.0.0.1, forwarder -> 1.1.1.1'
Set-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -ServerAddresses 127.0.0.1
$fw = @((Get-DnsServerForwarder).IPAddress | ForEach-Object { $_.IPAddressToString })
if ($fw -notcontains '1.1.1.1') { Add-DnsServerForwarder -IPAddress 1.1.1.1 | Out-Null }
"DNS servers now:  " + ((Get-DnsClientServerAddress -InterfaceIndex $nic.ifIndex -AddressFamily IPv4).ServerAddresses -join ', ')
"Forwarders:       " + (((Get-DnsServerForwarder).IPAddress | ForEach-Object { $_.IPAddressToString }) -join ', ')
Clear-DnsClientCache
ipconfig /registerdns | Out-Null
Restart-Service Netlogon
'Waiting 20 s for Netlogon to register the DC records...'
Start-Sleep -Seconds 20

Write-Section 'DNS tests'
try {
    $srv = Resolve-DnsName '_ldap._tcp.dc._msdcs.lab.local' -Type SRV -ErrorAction Stop | Where-Object Type -eq 'SRV'
    "SRV _ldap._tcp.dc._msdcs.lab.local: OK -> $($srv.NameTarget -join ', ')"
} catch { "SRV _ldap._tcp.dc._msdcs.lab.local: FAILED ($($_.Exception.Message))" }
try {
    $a = Resolve-DnsName 'dc01.lab.local' -Type A -ErrorAction Stop | Where-Object Type -eq 'A'
    "A dc01.lab.local: OK -> $($a.IPAddress -join ', ')"
} catch { "A dc01.lab.local: FAILED ($($_.Exception.Message))" }
try {
    Resolve-DnsName 'google.com' -Type A -ErrorAction Stop | Out-Null
    'Internet name google.com: OK'
} catch { "Internet name google.com: FAILED ($($_.Exception.Message))" }

Write-Section 'Active Directory'
Get-ADDomain | Format-List DNSRoot, NetBIOSName, DomainMode, PDCEmulator
Get-ADDomainController | Format-List HostName, IPv4Address, Site, IsGlobalCatalog

Write-Section 'dcdiag (advertising + basic DNS): passed/failed lines'
dcdiag /test:advertising /test:dns /dnsbasic 2>&1 | Select-String -Pattern 'passed test|failed test'

Write-Section 'Activation'
$slmgr = Join-Path $env:windir 'System32\slmgr.vbs'
$lic = Get-CimInstance SoftwareLicensingProduct -Filter "PartialProductKey IS NOT NULL AND Name LIKE 'Windows%'"
"License status: $($lic.LicenseStatus) (1 = licensed/activated)"
if ($lic.LicenseStatus -ne 1) {
    'Not activated yet: trying online activation (needs internet)...'
    cscript //nologo $slmgr /ato
}
cscript //nologo $slmgr /xpr

Write-Host ''
Write-Host 'Done. Take a screenshot of this window for docs/evidence/L2/.' -ForegroundColor Green
