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
The four machines are never all running at once: with the measured host use, the RAM below adds up to 17 GB. Wazuh, DC01 and WS01 together need up to 15 GB, so close other apps first.

| Machine | Software | RAM | Disk (max) | Runs when |
|---|---|---|---|---|
| SIEM | Wazuh 4.14.12 single-node (Docker on WSL 2), indexer heap 1 GB | 4 GB (`.wslconfig`) | ~50 GB | always, during lab work |
| DC01 | Windows Server 2025 Evaluation, Server Core | 2 GB | ~30 GB | always |
| WS01 | Windows 11 Enterprise Evaluation | 2.5 GB (was 3 GB until L3) | ~40 GB | always (off for DC-only attacks if needed) |
| KALI | Kali Linux 2026.3, no heavy desktop apps | 2 GB | ~20 GB | attack sessions only |
| Windows host | Windows and background services, measured idle after a restart | 6.5 GB | – | – |

## Domain (built in L2)
- Domain `lab.local` (NetBIOS `LAB`) on DC01, Windows Server 2025 Standard Evaluation (Server Core).
- OUs: `Lab Users`, `Lab Groups`, `Lab Servers`, `Lab Workstations` (WS01 joins here).
- 5 users: `alice.it`, `bob.it` (group `IT`); `carol.fin`, `dave.fin`, `erin.fin` (group `Finance`). `erin.fin` has a deliberately weak password for the password-spray test.
- Extra domain admin `adm.it`.
- Service account `svc-sql` with SPN `MSSQLSvc/dc01.lab.local:1433` (Kerberoasting target). On Server 2025 it uses AES by default. Detection is on the **4769 service-ticket request** (the attacker's action), not the offline crack, so the rule works for any encryption type.
- Honeypot service account `svc-honey` with an SPN (e.g. `MSSQLSvc/dc01.lab.local:14330`) that no real service uses and no logon. Any 4769 request for it is malicious, giving a near zero-false-positive Kerberoasting detection (scenario 3).
- GPO **Lab Audit Policy**, linked to the domain root and the Domain Controllers OU (link order 1). It sets advanced auditing for credential validation, Kerberos authentication and service tickets, user account and security group management, process creation, logon/logoff, account lockout and special logon. It also includes the command line in process-creation events (4688) and turns on PowerShell script-block logging (4104).
- Built with `scripts/l2-*.ps1`. They reach the VMs on a read-only VirtualBox virtual CD (`.viso`), not a shared folder. Passwords live only in a local file outside this repo.

## Cloud log sources (built in L7)
- AWS region ap-south-1, one CloudFormation stack (`configs/aws-l7.yaml`): a CloudTrail trail for all regions (management events), a private S3 bucket that deletes logs after 14 days, and a read-only IAM user for Wazuh.
- The alerts of the IIoT detection service come from its CloudWatch log group. That service is a separate project and is normally off.
- The Wazuh `aws-s3` module polls both sources every 5 minutes. Setup: `configs/aws-cloud-sources.md`.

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
