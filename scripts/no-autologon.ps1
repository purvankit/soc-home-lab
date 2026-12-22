#Requires -RunAsAdministrator
<#
  Turns off automatic sign-in (set up by the VirtualBox unattended install)
  and deletes the plain-text password that Windows keeps for it in the
  registry. Then sign out and sign in as the account you need.
    D:\no-autologon.ps1
#>
$k = 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion\Winlogon'
Set-ItemProperty -Path $k -Name AutoAdminLogon -Value '0'
Remove-ItemProperty -Path $k -Name DefaultPassword -ErrorAction SilentlyContinue
Remove-ItemProperty -Path $k -Name AutoLogonCount -ErrorAction SilentlyContinue
$v = Get-ItemProperty -Path $k
"AutoAdminLogon:  $($v.AutoAdminLogon)   (0 = off)"
"DefaultPassword: $(if ($v.PSObject.Properties.Name -contains 'DefaultPassword') { 'STILL PRESENT' } else { 'removed' })"
'Next: type  logoff  then sign in with Ctrl+Alt+Del -> Esc -> Other user -> LAB\Administrator'
