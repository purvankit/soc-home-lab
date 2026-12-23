# SOC Home Lab: progress log

Language: ASD-STE100 (Simplified Technical English). Newest entries are at the top of each milestone.

## Status

| # | Milestone | Status |
|---|---|---|
| L0 | Plan, host prep, repo | Passed 2026-12-22. The idle RAM is higher than the plan (see Open items). |
| L1 | Wazuh SIEM running | Passed 2026-12-22 |
| L2 | Active Directory domain | Passed 2026-12-22 |
| L3 | Telemetry | Passed 2026-12-23 |
| L4+L5 | Detection engineering (detection-first loop) | In progress. Events captured for scenarios 1–3. No detection rules written yet. |
| L6 | Incident response | Not started |
| L7 | Cloud and IIoT sources | Not started (deferred to late, kept) |
| L8 | Write-up and demo | Not started |

## Next 3 tasks (from the roadmap)

1. Scenario 3: apply the honeypot account `svc-honey` on DC01 (rebuild the delivery CD, re-run the populate script, re-snapshot `l4-ready`), then write and test the 4769 Kerberoasting rule.
2. Run scenarios 4–8, one at a time (LabNet only), and for each follow the loop: catch the event, write the rule, test it fires, write a Sigma copy and a coverage row.
3. Run a 2-hour benign baseline and tune any rule that fires. Build the ATT&CK Navigator layer.

## Open items

| Item | Action | When |
|---|---|---|
| Scheduled task events (4698) are not in the Lab Audit Policy. Scenario 7 needs them. | Add the subcategory "Other Object Access Events". | Before the L4 attacks |
| The Sysmon configuration does not record access to LSASS (event 10). Scenario 8 needs it. | Add a rule for `lsass.exe` to the configuration. | Before the L4 attacks |
| (done) KALI snapshot `l4-clean` taken; DC01/WS01 snapshot `l4-ready` taken. | — | L4 |
| RAM is limited. With Wazuh, DC01 and WS01 on, the laptop had 2.4 GB available. KALI needs 2 GB. | Close other applications. Measure again before the attacks start. | L4 |
| The Wazuh vulnerability scanner downloaded a database of 14 GB. Drive E: has 188 GB free. | Decide if the lab needs the scanner. If not, disable it. | Before L4 |
| LabNet VMs can connect to all host services on 127.0.0.1 through 10.10.10.1. | Do not attack 10.10.10.1. This is in the rules of engagement. | L4 |

## Log

### L4+L5: Detection engineering (detection-first, in progress)

**2026-12-23**
- Wrote and live-tested the first two detection rules. Rule 100100 (password spray, T1110.003, level 10): 3+ different users fail from one source IP in 5 minutes. Rule 100101 (spray succeeded, T1078/T1110, level 12): a successful logon from a source that tripped 100100 within 5 minutes. Deployed both to the manager and validated the config. The first live test showed a false positive: 100101 fired on ANONYMOUS LOGON (NetExec opens a null session first). Tuned 100101 to exclude ANONYMOUS LOGON and machine accounts, then re-tested: 100100 fired on the spray and 100101 fired only on the real user `erin.fin` (0 hits on ANONYMOUS LOGON). Evidence: `docs/evidence/L4/s1-s2-rules-fired-query.json`. Filled the rows in `docs/detection-coverage.md`. Note: both VMs froze once (host RAM pressure) and were rebooted; DC01's agent reconnected on boot.
- Adopted a detection-first direction (new roadmap `_private/roadmap/SOC lab detection-first plan.pdf`). The attacks only make events; the deliverable is the detection (Wazuh rule + Sigma + a row in `docs/detection-coverage.md`), and each rule catches the attacker's action, not the result. Merged the attack and detection milestones into one per-scenario loop. Scenario 3 is now a single Kerberoast run detected on the 4769 request, with a honeypot account `svc-honey` for a near zero-false-positive rule (added to `scripts/l2-ad-populate.ps1`, to apply on DC01). Removed the earlier RC4 before/after approach and `scripts/l4-svc-sql-rc4.ps1`. Decisions: cloud/IIoT kept but deferred; Wazuh active response kept; demo video kept for last. Created `docs/detection-coverage.md`. Updated the private project notes and roadmap, `attacks/plan.md`, `docs/lab-plan.md`, and the attack matrix. Moved the new roadmap into `_private/` so it stays off GitHub.
- Redesigned Scenario 3 (Kerberoasting) as a before-and-after demonstration. Reason: Server 2025 defaults `svc-sql` to AES, so the default Impacket roast (which asks for RC4) was refused (`KDC_ERR_ETYPE_NOSUPP`) with no crackable ticket. New plan: (3a) roast the AES-default account with an AES-capable tool to show AES resists cracking; (3b) flip `svc-sql` to RC4 (the misconfiguration a real company might have), roast again for a fast-cracking RC4 ticket, then revert. The detection catches the RC4 downgrade. Updated `attacks/plan.md`, `docs/lab-plan.md`, `scripts/l2-ad-populate.ps1`, the private attack matrix, and added `scripts/l4-svc-sql-rc4.ps1` (flip/revert, no passwords). The earlier refusal is kept as evidence `docs/evidence/L4/s3-rc4-refused-on-aes-default.json`. Not yet run.
- Captured Scenario 2 (spray succeeds, T1078/T1110). This is the success half of the same NetExec run, not a new attack. From 10.10.10.66, the four 4625 failures are followed by a 4624 type-3 NTLM success for `erin.fin` at 09:27:36 UTC (rule 92652, level 6) — four failures then a success, same source, inside 8 seconds. Evidence: `docs/evidence/L4/s2-spray-success-query.json` (and dashboard screenshot).
- Ran Scenario 1 (password spray, T1110.003) from KALI to DC01 with NetExec over SMB. One weak password against the five users. Window 14:55–14:58 local (09:25–09:28 UTC). Result: four failed logons (event 4625, rule 60122, level 5) for `alice.it`, `bob.it`, `carol.fin`, `dave.fin` at 09:27:28–09:27:34 UTC, all from 10.10.10.66, logon type 3. Four matching 4776 NTLM failures. One success for `erin.fin` (event 4624). The authentication was NTLM, not Kerberos. Evidence: `docs/evidence/L4/s1-spray-query.json` (and dashboard screenshot). Wrote `attacks/plan.md`.
- Applied both logging fixes inside the VMs and verified them: DC01 audit "Other Object Access Events" = Success (event 4698); WS01 Sysmon event 10 logs access to LSASS; WS01 pulled the audit policy.
- Installed Atomic Red Team on WS01 (needed for scenarios 5 and 8). Microsoft Defender blocked the first attempt. Added a Defender folder exclusion for `C:\AtomicRedTeam` (lab VM only, a recorded deviation), then the install succeeded.
- Made the snapshot `l4-ready` of DC01 and WS01 (powered off). This is the baseline to run the 8 scenarios from and to revert to. No attack has run yet.
- Prepared the two logging fixes on the host. Added subcategory "Other Object Access Events" to `scripts/l2-audit-gpo.ps1` (event 4698). Added an LSASS rule to the Sysmon configuration (Sysmon event 10). Built the delivery CD `lab-l4.viso` and attached it to DC01 and WS01. Made the KALI snapshot `l4-clean`. The fixes are not yet applied inside the VMs.
- Compared the 8 scenarios with the logging configuration. Found 2 gaps: event 4698 and Sysmon event 10 are not recorded. See Open items.

### L3: Telemetry (passed)

**2026-12-23**
- Examined all L2 and L3 files for secrets. Found none. Committed the files and pushed them to GitHub.
- Made the snapshot `l3-telemetry` of DC01 and of WS01 (powered off). This is the clean baseline for L4.
- Completed the memory measurement (30 samples in 29 minutes, 2 agents connected). Peak: 2.09 GiB, 55% of the 3.82 GiB that Docker can use. No container stopped. The 4 GB limit is sufficient for normal use. Evidence: `docs/evidence/L3/docker-stats-summary.txt`, `docker-stats-30min.csv`.
- Drive E: has 190 GB free. The change came from files outside the lab. All lab files are present.

**2026-12-22**
- Found that drive E: decreased from 74 GB to 46 GB free. The primary cause is the Wazuh vulnerability database (14 GB in Docker).
- Started a 30-minute measurement of the Wazuh memory with 2 agents connected.
- Recorded the Wazuh dashboard. It shows 2 active agents and the test events of DC01 and WS01. Evidence: `docs/evidence/L3/dashboard-agents.png`, `dashboard-query.png`, `dashboard-events.png`.
- Ran `l3-test-events` on DC01 and WS01. Events 4625, Sysmon 1 (`whoami`) and 4104 were searchable in less than 16 seconds. The limit is 2 minutes. Evidence: `docs/evidence/L3/gate-results.txt`, `gate-events.json`, `dc01-install-and-test.png`, `ws01-install-and-test.png`.
- Added 2 Wazuh rules (100010 and 100011, level 3) in `rules/local_rules.xml`. Reason: the built-in base rules for 4104 and Sysmon 1 have level 0, so Wazuh does not store these events.
- Installed Sysmon and the Wazuh agent on DC01 and WS01. Both agents are active. The Security, Sysmon and PowerShell channels send events.
- Made sure that WS01 does not sign in automatically.
- Wrote `scripts/l3-install.ps1` (Sysmon, Wazuh agent, event channels) and `scripts/l3-test-events.ps1` (4625, `whoami /all`, encoded PowerShell). Put them on the virtual CD with the installers. The signatures of the installers are valid. The CD does not contain passwords now.
- Selected Sysmon 15.31 with the SwiftOnSecurity configuration. Details: `configs/sysmon.md`.
- Decreased the WS01 memory from 3 GB to 2.5 GB.
- Started Wazuh with the 4 GB limit. The indexer status is green, the dashboard opens, and ports 1514 and 1515 are open. The containers use approx. 2.05 GiB with no agents. The laptop has approx. 5 GB available.
- Decreased the WSL 2 memory limit from 6 GB to 4 GB (`configs/.wslconfig`). Reason: the laptop has 9.3 GB available, and DC01 and WS01 use 5 GB. The Wazuh peak was 2.25 GiB in L1.
- Measured the idle RAM again after a restart: 6.5 GB of 15.9 GB in use. Before the restart, it was 10.3 GB. Evidence: `docs/evidence/L0/ram-idle-after-restart.png`.

### L2: Active Directory domain (passed)

**2026-12-22**
- Made the snapshot `l2-clean` of DC01 and of WS01 (powered off). This is the clean baseline.
- Did the L2 gate checks. All checks passed. `Get-ADDomain` shows `lab.local`. `LAB\alice.it` signed in on WS01. `gpresult` shows "Lab Audit Policy" on WS01. The 10 audit subcategories and the 2 logging values are correct on DC01 and WS01. Evidence: `docs/evidence/L2/dc01-gate-1.png`, `dc01-gate-2.png`, `ws01-gate-1.png`, `ws01-gate-2.png`.
- Disabled the automatic sign-in on DC01. Removed the stored plain-text password.
- Activated Windows on WS01.
- Joined WS01 to `lab.local` in the OU `Lab Workstations`. The address is 10.10.10.20 and the DNS server is 10.10.10.10.
- Completed the Windows 11 installation on WS01.
- Started the unattended Windows 11 installation on WS01.
- Made the snapshot `l2-dc-configured` of DC01 (powered off). It is a return point before the WS01 work.
- Ran `l2-audit-gpo` on DC01. Created the GPO "Lab Audit Policy" with 10 audit subcategories, the 4688 command line and PowerShell script-block logging. Linked it to the domain and to the Domain Controllers OU. On DC01, `auditpol` shows all 10 subcategories and both registry values are 1. Evidence: `docs/evidence/L2/dc01-gpo.jpeg`.
- Ran `l2-ad-populate` on DC01. Created 4 OUs, the groups `IT` and `Finance`, 5 users, `adm.it` (Domain Admins) and `svc-sql` (SPN `MSSQLSvc/dc01.lab.local:1433`). Evidence: `docs/evidence/L2/dc01-populate.jpeg`.
- Ran `l2-dc01-fix` on DC01. Result: DNS client is 127.0.0.1 and the forwarder is 1.1.1.1. The SRV record, `dc01.lab.local` and `google.com` resolve. `dcdiag` passed Connectivity, Advertising and DNS. Windows is activated; the evaluation expires on 2027-06-20. Evidence: `docs/evidence/L2/dc01-fix-1.jpeg`, `dc01-fix-2.jpeg`.
- Added 2 short helper scripts to the virtual CD: `l2-go.ps1` (runs an L2 script as LAB\Administrator) and `no-autologon.ps1` (disables automatic sign-in and removes the stored plain-text password). Reason: DC01 has no Guest Additions, so the shared clipboard does not operate. Commands in the VMs must be short.
- Stopped Wazuh to make RAM available for DC01 and WS01. The data stays on disk.
- Generated the installation media for WS01 again. The old media referred to a folder that no longer exists. The new media installs Windows 11 Enterprise Evaluation and Guest Additions.
- Attached a read-only virtual CD to DC01. The CD contains the L2 scripts and the lab passwords. DC01 has no shared folder.
- Created the lab passwords in a local file outside Git. `erin.fin` and `svc-sql` have weak passwords on purpose (L4 targets).
- Wrote 5 PowerShell scripts in `scripts/`: `l2-dc01-fix`, `l2-ad-populate`, `l2-audit-gpo`, `l2-ws01-join`, `l2-gate-check`.
- Found that DC01 uses 1.1.1.1 as its DNS server. A domain controller must use itself. Otherwise, WS01 cannot find the domain. The script `l2-dc01-fix` corrects this.
- Examined DC01. It runs Windows Server 2025 Standard Evaluation (Server Core). The domain `lab.local` already exists.

### L1: Wazuh SIEM running (passed)

**2026-12-22**
- Measured the Wazuh memory for 30 minutes. Peak: 2.25 GiB (39% of the 6 GB limit). No agents were connected. Evidence: `docs/evidence/L1/docker-stats-summary.txt`.
- Connected from KALI to `10.10.10.1:1514`. The port is open. Evidence: `labnet-1514.jpeg`.
- Found that the LabNet address 10.10.10.2 does not operate in VirtualBox 7.2. The agents will use the gateway 10.10.10.1. It goes to the host loopback.
- Bound all Wazuh ports to 127.0.0.1. Reason: a Docker firewall rule allowed connections from the Wi-Fi network. No Windows Firewall change was necessary.
- Did a restart test (`docker compose down` and `up`). All data stayed. Evidence: `compose-restart.txt`.
- Replaced all default Wazuh passwords. The new passwords are in a local file outside Git. The old passwords do not operate.
- Installed Wazuh 4.14.12 single-node in Docker. Reason for 4.14.12: version 5.0.0 needs 8 GB RAM.
- Set the WSL 2 memory limit to 6 GB (`configs/.wslconfig`).

### L0: Plan, host prep, repo (passed)

**2026-12-22**
- Recorded the idle RAM (`docs/evidence/L0/ram-idle.jpeg`): 10.3 GB of 15.9 GB in use. The re-measurement is deferred.
- Pushed the repository to GitHub (public). The secret check found no secrets.
- Recorded the host check (`docs/evidence/L0/host-check.txt`).
- Moved the Docker data disk from C: to E:. The free space on C: increased from 23 GB to 39.8 GB.
- Disabled drag-and-drop on KALI. The shared clipboard stays on.
- Removed the global shared folder. Only the 3 non-lab VMs keep the folder. The lab VMs have no shared folders.
- Created LabNet (10.10.10.0/24, no DHCP), the README, the lab plan and the diagram.
