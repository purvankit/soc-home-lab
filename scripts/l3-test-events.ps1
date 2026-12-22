<#
  L3 "test events": makes the three events that the L3 gate looks for.
    DC01:  D:\l3-test-events.ps1
    WS01:  powershell -ep bypass D:\l3-test-events.ps1

  1. A failed logon with a user that does not exist (Security 4625).
     No real account is touched, so nothing can be locked out.
  2. whoami /all (Sysmon 1, process create).
  3. An encoded PowerShell Write-Output command (PowerShell 4104).
#>
$ErrorActionPreference = 'Stop'
$tag = "L3TEST-$env:COMPUTERNAME-$(Get-Date -Format 'HHmmss')"
"Tag: $tag   Start: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"

Add-Type -Namespace Lab -Name Logon -MemberDefinition @'
[DllImport("advapi32.dll", SetLastError = true, CharSet = CharSet.Unicode)]
public static extern bool LogonUser(string user, string domain, string password, int type, int provider, out IntPtr token);
'@
$token = [IntPtr]::Zero
$ok = [Lab.Logon]::LogonUser('l3-no-such-user', '.', $tag, 3, 0, [ref]$token)
"1. Failed logon (4625): $(if ($ok) { 'UNEXPECTED SUCCESS' } else { 'made' })"

whoami.exe /all | Out-Null
'2. whoami /all (Sysmon 1): made'

$enc = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes("Write-Output '$tag'"))
$out = powershell.exe -NoProfile -EncodedCommand $enc
"3. Encoded PowerShell (4104): $(if ("$out" -match $tag) { 'made' } else { 'FAILED' })"
"End: $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss')"
