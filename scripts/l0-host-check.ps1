<#
.SYNOPSIS
  Records host resources and lab network/VM settings as gate evidence.
.DESCRIPTION
  Read-only. Reports RAM, free disk, VirtualBox version, the LabNet NAT network,
  the lab VMs (DC01, WS01, Kali) and where WSL/Docker keep their data.
  Only lab VMs are listed, so other VirtualBox machines on the host stay private.
.EXAMPLE
  powershell -ExecutionPolicy Bypass -File scripts\l0-host-check.ps1 -OutFile docs\evidence\L0\host-check.txt
#>
param(
    [string]$OutFile = "",
    [string[]]$LabVms = @("DC01", "WS01"),
    [string]$KaliPattern = "kali",
    [string]$NatNetwork = "LabNet"
)

$ErrorActionPreference = "Continue"
$vbox = "C:\Program Files\Oracle\VirtualBox\VBoxManage.exe"
$lines = New-Object System.Collections.Generic.List[string]
function Add-Line([string]$s = "") { $lines.Add($s) }

Add-Line "SOC home lab: host check"
Add-Line ("Taken: {0:yyyy-MM-dd HH:mm} (local time)" -f (Get-Date))
Add-Line ""

# RAM
$os = Get-CimInstance Win32_OperatingSystem
$cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
Add-Line "== Memory and CPU"
Add-Line ("RAM total: {0:N1} GB   free now: {1:N1} GB" -f ($os.TotalVisibleMemorySize / 1MB), ($os.FreePhysicalMemory / 1MB))
Add-Line ("CPU: {0} ({1} logical processors)" -f $cpu.Name.Trim(), $cpu.NumberOfLogicalProcessors)
Add-Line ""

# Disk
Add-Line "== Disk (fixed drives)"
Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" | ForEach-Object {
    Add-Line ("{0}  size {1,7:N1} GB   free {2,7:N1} GB" -f $_.DeviceID, ($_.Size / 1GB), ($_.FreeSpace / 1GB))
}
Add-Line ""

# VirtualBox and LabNet
Add-Line "== VirtualBox"
if (Test-Path $vbox) {
    Add-Line ("Version: " + ((& $vbox --version) -join ""))
    Add-Line ""
    Add-Line "== NAT network '$NatNetwork'"
    $nat = & $vbox natnetwork list $NatNetwork 2>$null
    $nat | Where-Object { $_ -match '^(Name|Enabled|Network|Gateway|DHCP Server|IPv6):' } | ForEach-Object { Add-Line $_ }
    $pf = & $vbox list natnets 2>$null | Select-String -Pattern 'Port-forwarding'
    Add-Line ("Port forwards into LabNet: " + $(if ($pf) { $pf -join "; " } else { "none" }))
    Add-Line ""

    # Lab VMs only
    $kali = (& $vbox list vms) | Where-Object { $_ -match "^`"([^`"]*$KaliPattern[^`"]*)`"" } | ForEach-Object { $Matches[1] }
    $names = @($LabVms) + @($kali) | Where-Object { $_ }
    Add-Line "== Lab VMs"
    foreach ($n in $names) {
        $info = & $vbox showvminfo $n --machinereadable 2>$null
        if (-not $info) { Add-Line "$n : NOT FOUND / inaccessible"; continue }
        $kv = @{}
        foreach ($l in $info) { if ($l -match '^"?([^"=]+)"?="?(.*?)"?$') { $kv[$Matches[1]] = $Matches[2] } }
        $shared = ($info | Where-Object { $_ -match '^SharedFolderName' }).Count
        $cfg = if ($kv['CfgFile']) { $kv['CfgFile'] -replace '\\\\', '\' } else { '?' }
        Add-Line ("{0}" -f $n)
        Add-Line ("  state {0} | RAM {1} MB | CPUs {2} | NIC1 {3} {4}" -f $kv['VMState'], $kv['memory'], $kv['cpus'], $kv['nic1'], $kv['nat-network1'])
        Add-Line ("  config: {0}" -f $cfg)
        Add-Line ("  host shared folders visible: {0} | clipboard: {1} | drag-and-drop: {2}" -f $shared, $kv['clipboard'], $kv['draganddrop'])
        $snap = $info | Where-Object { $_ -match '^SnapshotName' } | ForEach-Object { ($_ -split '=', 2)[1].Trim('"') }
        Add-Line ("  snapshots: {0}" -f $(if ($snap) { $snap -join ", " } else { "none" }))
    }
} else {
    Add-Line "VirtualBox not found at $vbox"
}
Add-Line ""

# WSL and Docker data locations
Add-Line "== WSL distros and data location"
Get-ChildItem HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss -ErrorAction SilentlyContinue | ForEach-Object {
    $p = Get-ItemProperty $_.PSPath
    Add-Line ("{0} -> {1}" -f $p.DistributionName, ($p.BasePath -replace '^\\\\\?\\', ''))
}
$dockerVhdx = Get-ChildItem -Recurse -Force -Filter docker_data.vhdx -ErrorAction SilentlyContinue `
    -Path "$env:LOCALAPPDATA\Docker", "E:\docker-data" |
    Select-Object -First 3
foreach ($d in $dockerVhdx) { Add-Line ("Docker data disk: {0} ({1:N1} GB)" -f $d.FullName, ($d.Length / 1GB)) }
if (-not $dockerVhdx) { Add-Line "Docker data disk: not found in the default or E:\docker-data location" }
$wslcfg = "$env:USERPROFILE\.wslconfig"
Add-Line (".wslconfig: " + $(if (Test-Path $wslcfg) { ((Get-Content $wslcfg) -join " | ") } else { "not present" }))

$text = $lines -join "`r`n"
if ($OutFile) {
    $dir = Split-Path -Parent $OutFile
    if ($dir -and -not (Test-Path $dir)) { New-Item -ItemType Directory -Force $dir | Out-Null }
    $text | Out-File -FilePath $OutFile -Encoding utf8
    Write-Output "Written to $OutFile"
}
Write-Output $text
