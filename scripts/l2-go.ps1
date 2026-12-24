<#
  Short launcher for DC01 (typing is slow: the VM has no shared clipboard).
  Opens a new PowerShell window as LAB\Administrator that runs one L2 script
  and stays open. Nothing has to be typed in the new window.
    D:\l2-go.ps1 fix        -> l2-dc01-fix.ps1
    D:\l2-go.ps1 populate   -> l2-ad-populate.ps1
    D:\l2-go.ps1 gpo        -> l2-audit-gpo.ps1
    D:\l2-go.ps1 gate       -> l2-gate-check.ps1
    D:\l2-go.ps1 honey      -> l4-honeypot.ps1
#>
param([Parameter(Mandatory = $true)][ValidateSet('fix', 'populate', 'gpo', 'gate', 'honey')][string]$Step)
$map = @{ fix = 'l2-dc01-fix.ps1'; populate = 'l2-ad-populate.ps1'; gpo = 'l2-audit-gpo.ps1'; gate = 'l2-gate-check.ps1'; honey = 'l4-honeypot.ps1' }
$file = Join-Path $PSScriptRoot $map[$Step]
Start-Process powershell.exe -Credential 'LAB\Administrator' -WorkingDirectory 'C:\' `
    -ArgumentList '-NoExit', '-ExecutionPolicy', 'Bypass', '-File', "`"$file`""
