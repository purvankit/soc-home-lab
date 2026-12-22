# Lab plan

## Host
| Item | Value |
|---|---|
| Laptop | Windows 11 Home, AMD Ryzen 7 5800H (16 threads), 16 GB RAM |
| Hypervisor | VirtualBox 7.2 (runs on top of Hyper-V because WSL 2 is enabled, so it is slower but acceptable) |
| SIEM runtime | Wazuh single-node in Docker Desktop (WSL 2 backend) |
| Storage | VM disks and Docker data on the large data drive (E:); the system drive (C:) is kept for the OS |

## Network
**VirtualBox NAT Network `LabNet`: 10.10.10.0/24.** VMs can reach the internet for updates and activation; nothing outside can open connections into them. **DHCP is off**, so every machine uses a static address.

| Host | IP | Role | DNS |
|---|---|---|---|
| gateway | 10.10.10.1 | VirtualBox NAT gateway | – |
| DC01 | 10.10.10.10 | Domain controller, `lab.local`, AD DS + DNS | itself (forwarders for internet names) |
| WS01 | 10.10.10.20 | Domain workstation | 10.10.10.10 |
| KALI | 10.10.10.66 | Attacker | 10.10.10.10 |
| Wazuh | 10.10.10.1 (gateway → host loopback) | SIEM manager, indexer, dashboard | – |

Wazuh agents on DC01 and WS01 reach the manager at **10.10.10.1** on **TCP 1514 (events)** and **1515 (enrolment)**. In VirtualBox 7.2, connections to the LabNet gateway address reach the Windows host's `127.0.0.1`, and all Wazuh ports are published on `127.0.0.1` only. LabNet's configured loopback mapping (`127.0.0.1=2`) does **not** work: 10.10.10.2 doesn't even answer ARP (tested from KALI in L1). As a result:
- the manager address doesn't change when the laptop moves between Wi-Fi networks;
- no Wazuh port (dashboard 443, indexer 9200, API 55000, agents 1514/1515) can be reached from the Wi-Fi or any other outside network, so no Windows Firewall rule is needed (decided in L1).
- **Side effect:** every LabNet VM, KALI included, can reach *any* service listening on the host's `127.0.0.1` through 10.10.10.1. The Wazuh services are protected by changed passwords. The host (10.10.10.1) is **out of scope** for attacks (see rules of engagement).

## Machines and sizing
The four machines are never all running at once: the RAM caps below add up to the full 16 GB.

| Machine | Software | RAM | Disk (max) | Runs when |
|---|---|---|---|---|
| SIEM | Wazuh 4.14.12 single-node (Docker on WSL 2), indexer heap 1 GB | 6 GB (`.wslconfig`) | ~50 GB | always, during lab work |
| DC01 | Windows Server 2025 Evaluation, Server Core | 2 GB | ~30 GB | always |
| WS01 | Windows 11 Enterprise Evaluation | 3 GB (2.5 GB if tight) | ~40 GB | always (off for DC-only attacks if needed) |
| KALI | Kali Linux 2026.3, no heavy desktop apps | 2 GB | ~20 GB | attack sessions only |
| Windows host | Docker Desktop, VirtualBox, browser | ~3 GB | – | – |

## Domain (built in L2)
- Domain `lab.local` on DC01.
- 5 users; one has a deliberately weak password for the password-spray test.
- Groups `IT` and `Finance`; an extra domain admin `adm.it`.
- Service account `svc-sql` with an SPN (Kerberoasting target).
- GPO **Lab Audit Policy**: advanced auditing of logon, account management, security group management, process creation (with command line) and Kerberos service tickets, plus PowerShell script-block logging.

## Rules of engagement
1. Attacks run **only inside LabNet**, against DC01 and WS01. No scanning or attacking of the home network, the college network, anything on the internet, or the gateway 10.10.10.1 (it leads to the host's own services).
2. **No host shared folders or drag-and-drop on lab VMs.** The attacker VM must not be able to reach host files. The shared clipboard is allowed, so commands can be pasted in.
3. Lab VMs never use real accounts or real passwords.
4. Take a clean snapshot before attack sessions and revert to it afterwards.
5. Microsoft Defender stays on. If it blocks a scenario, that is recorded as a finding; any exclusion is lab-only and documented.
6. Passwords, keys and Wazuh certificates are never committed. Evidence screenshots are checked for secrets before committing.

## Licences
- Windows Server 2025 Evaluation: 180 days, and it must activate online within the first 10 days (DC01 needs internet in its first days).
- Windows 11 Enterprise Evaluation: time-limited trial.
- Wazuh, Sysmon, Atomic Red Team, Kali and Sigma are free.
