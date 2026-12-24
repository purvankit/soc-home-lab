# SOC Home Lab: progress log

Language: ASD-STE100 (Simplified Technical English). Newest entries are at the top of each milestone.

## Status

| # | Milestone | Status |
|---|---|---|
| L0 | Plan, host prep, repo | Passed 2026-12-22. The idle RAM is higher than the plan (see Open items). |
| L1 | Wazuh SIEM running | Passed 2026-12-22 |
| L2 | Active Directory domain | Passed 2026-12-22 |
| L3 | Telemetry | Passed 2026-12-23 |
| L4+L5 | Detection engineering (detection-first loop) | Passed 2026-12-24. All 8 scenarios detected (rules 100100-100109), each fires on its attack and stayed silent through a ~4 h benign baseline (0 custom-rule alerts while 1733 normal alerts flowed). Scenario 8's rule is validated live via a target-swapped clone, because Defender + UEFI-locked LSASS PPL block the real attack (finding). Correlation rule 100101, Sigma copies, coverage matrix and ATT&CK Navigator layer all done. |
| L6 | Incident response | Passed 2026-12-24. The 3 reports are written. The active response blocked KALI for 180 s after rule 100101 and then unblocked, tested live. All VMs restored to their clean baselines. |
| L7 | Cloud and IIoT sources | Passed 2026-12-25, with one open item: the cost check (see Open items). CloudTrail events and IIoT alerts are in Wazuh, both cloud rules fired on live tests, and the Wazuh user cannot write or delete. |
| L8 | Write-up and demo | Not started |

## Next 3 tasks (from the roadmap)

1. Start L8: write the README (problem, lab diagram, how to rebuild the lab, detection matrix, links to the 3 reports).
2. Write the table that maps the lab controls to a framework (NIST CSF 2.0 or ISO 27001).
3. Record the 2 to 3 minute demo video and examine the repository history for secrets.

## Open items

| Item | Action | When |
|---|---|---|
| The AWS cost of L7 is not measured yet. Billing data is about 1 day late. | Examine the CloudTrail and S3 lines in AWS Billing. The target is less than 1 dollar. | From 2026-12-26, before the end of L8 |
| (done) Scheduled task events (4698) are audited and proven by scenario 7 (rule 100107 fired). | — | L4 |
| (done) Sysmon records access to LSASS (event 10) and rule 100109 detects it. The scenario-8 attack is blocked by Defender ASR + UEFI-locked LSASS PPL (a finding); rule logic validated live with a target-swapped clone. | — | L4 |
| (done) DC01 snapshot `l4-ready-honeypot` (incl. svc-honey). WS01 `l4-ready`, KALI `l4-clean`. | — | L4 |
| RAM is limited. With Wazuh, DC01 and WS01 on, the laptop had 2.4 GB available. KALI needs 2 GB. | Close other applications. Measure again before the attacks start. | L4 |
| The Wazuh vulnerability scanner downloaded a database of 14 GB. Drive E: has 188 GB free. | Decide if the lab needs the scanner. If not, disable it. | Before L4 |
| LabNet VMs can connect to all host services on 127.0.0.1 through 10.10.10.1. | Do not attack 10.10.10.1. This is in the rules of engagement. | L4 |

## Log

### L7: Cloud and IIoT log sources (passed 2026-12-25)

**2026-12-25**
- Updated the project documents before L8: the baseline status of rules 100100-100109 (clean, measured on 2026-12-24) in the coverage matrix and the attack plan, the cloud section in `docs/lab-plan.md`, and the Docker Compose diff.
- Closed L7. The project owner decided to accept it before the cost check, which stays in Open items. All other gate checks passed.
- Deleted the temporary IAM user of the sign-in test.
- Live test of the IIoT rule. Started one task of the IIoT detection service, ran its `spoof` attack one time (forged frequency values from `feeder-01`), then set the service back to 0 tasks. Rule 100113 (level 12) fired on the high alert 58.9 s after the service wrote it. Rule 100112 (level 3) recorded the medium alert. Evidence: `docs/evidence/L7/cloud-rules-fired.json`.
- Live test of the sign-in rule. A temporary IAM user with no MFA and no permissions signed in to the AWS console at 18:39:16 UTC on 2026-12-24. Rule 100111 (level 10) fired 9 min 51 s later. FINDING: AWS recorded this sign-in in eu-north-1, but the lab uses ap-south-1. A trail for one region would miss it.
- Rule 100110 (root sign-in) is tested with sample events only. No root sign-in was made on purpose.
- Wrote 3 Sigma copies, 3 rows in the coverage matrix, the technique T1078.004 in the Navigator layer, and `configs/aws-cloud-sources.md`.
- Tested the permissions of `wazuh-reader` with its own key: 10 of 10 checks passed. It can list the trail bucket and the IIoT log streams. AWS refused the other 8 actions, which include write and delete in the bucket and in the log group. Evidence: `docs/evidence/L7/wazuh-user-deny-test.txt`.
- Connected Wazuh to AWS and restarted the manager, so rules 100110-100113 are active. The first real CloudTrail event (`PutBucketPolicy`, 18:30:30 UTC on 2026-12-24) was in Wazuh 3 min 38 s later (rule 80202).
- Deployed `configs/aws-l7.yaml` as the CloudFormation stack `soc-lab-l7` in ap-south-1. The trail records management events in all regions. The bucket blocks public access and deletes objects after 14 days. The user `wazuh-reader` has only the read-only policy and no key yet.
- Wrote `scripts/l7-wazuh-key.sh` (saves the key directly in a local file and does not show it) and `configs/aws-s3-wodle.xml` (the Wazuh AWS module). Added the module to the local manager configuration. It starts after the key exists.

**2026-12-24**
- Wrote the L7 rules and tested them with sample events in `wazuh-logtest`. Rule 100110 (level 12): root console sign-in. Rule 100111 (level 10): IAM user console sign-in without MFA. Rule 100112 (level 3): any alert of the IIoT detection service. Rule 100113 (level 12): high or critical IIoT alert. Sign-ins with MFA, failed sign-ins and federated sign-ins did not cause the new rules to fire. The manager is not restarted yet and no real cloud event was received, so these are not live tests.
- Wrote `rules/local_decoder.xml` for the IIoT alert line, because it is plain text and not JSON. The Wazuh pre-decoder removes the time and the first word, so the decoder starts at the word `ALERT`.
- Wrote `configs/aws-l7.yaml`, a CloudFormation template: a trail for all regions (management events), a private S3 bucket that deletes logs after 14 days, and a read-only IAM user for Wazuh. The template makes no access key.

### L6: Incident response (passed 2026-12-24)

**2026-12-24**
- Committed and pushed L6 to the public repo (commit `84f8e41`): the 3 reports, the active-response config and script, and the L6 evidence. The pre-push scans found no secrets and no forbidden words. Deleted the stray `L6` snapshots from DC01 and WS01, so each VM is on its clean baseline snapshot. **L6 is complete.** Updated the resume notes to point at L7.
- Restored the VMs to their clean baselines to end the session: DC01 to `l4-ready-honeypot`, WS01 to `l4-ready`, KALI to `l4-clean`. The WS01 restore removed the scenario-7 task `SOCLabPersist` and Run key `SOCLabRun`, which closes IR-003.
- Tested the active response from end to end. A spray from KALI (10.10.10.66) made rule 100100 fire (17:49:39 UTC), then rule 100101 (17:49:44 UTC). DC01 ran `netsh` and blocked the address at 17:49:46 UTC, then removed the block at 17:52:46 UTC. The block started 1.8 s after the compromise alert and lasted 180.2 s, as configured. The response ran on the agent (DC01), so the manager `active-responses.log` is empty and the manager logged the two actions as rule 657. Evidence: `docs/evidence/L6/ar-block-chain.json`. Updated IR-001 and `configs/active-response.md` with the result. **L6 gate met.**
- Configured the active response on the Wazuh manager. When rule 100101 fires, DC01 blocks the source address with `netsh` for 180 seconds. Files: `configs/active-response.md`, `configs/active-response-ossec.xml`, `scripts/l6-watch.ps1` (records the block and unblock times on DC01).
- Wrote `reports/IR-001.md` (password spray and successful logon), `reports/IR-002.md` (Kerberoasting) and `reports/IR-003.md` (new domain administrator and persistence). Got the full event timelines from the indexer. Evidence: `docs/evidence/L6/`.
- New findings from the reports: (a) the refused Kerberoasting event has no account name, but a logon event from the same address less than 40 ms before it identifies `erin.fin`; (b) event 4688 put the password of `eviladmin` in the SIEM in clear text, so it is removed from the evidence; (c) the persistence items of scenario 7 were not removed from WS01.

### L4+L5: Detection engineering (detection-first, passed 2026-12-24)

**2026-12-24**
- Ran the benign baseline, the last item on the L4+L5 gate. Both agents stayed Active and idle (no attacks, KALI off) from 13:11 to 17:20 UTC, about 4 hours (the gate asks for 2). During the window the indexer received 1733 normal alerts (DC01 1442, WS01 291) from built-in Wazuh rules, so the pipeline was alive the whole time. Queried the custom detection rules (100100-100109) over the same window: 0 alerts. So every rule is silent on real baseline traffic and none needed tuning. **L4+L5 passed.** Evidence: `docs/evidence/L4/baseline-clean-query.json`.
- Finished the L4 write-up work (host-side, no VMs). Documented scenarios 4-8 in `attacks/plan.md` (it held only 1-3 before). Built `docs/attack-navigator.json`, a MITRE ATT&CK Navigator layer that highlights the 11 techniques covered by rules 100100-100109. Confirmed the GitHub remote still shows only through L3 (`origin/main` = `615a57a`); all detection work is local and unpushed. Reverted the scenario-8 test state on WS01 (removed the temporary notepad entry from the Sysmon config and deleted the dump files).
- Ran scenario 8 (LSASS memory access, T1003.001) on WS01, as `adm.it` (elevated). Command: `rundll32 comsvcs.dll, MiniDump <lsass_pid> ... full`. TWO findings, both defensive wins: (a) Microsoft Defender (ASR) blocked the dump before the handle opened, so no Sysmon event 10 was produced at all; (b) LSASS runs as a Protected Process with a UEFI lock (RunAsPPL = 0x2, RunAsPPLBoot = 0x2), so even an elevated Task Manager dump of lsass was denied. The attack cannot touch LSASS to make telemetry - strong defense-in-depth. Wrote rule 100109 (level 12): Sysmon event 10 where the target is lsass.exe and the granted access includes PROCESS_VM_READ (the 0x10 bit), excluding Defender's MsMpEng. First version over-fired 16 times on benign svchost query access (mask 0x1000); fixed to a positive VM_READ match, which is baseline-clean. Because the real attack makes no event (and wazuh-logtest cannot reproduce the windows_eventchannel decoder that Windows rules need), validated the rule logic live with a target-swapped clone: a temporary rule 100199 (identical to 100109 but targeting notepad.exe) fired twice on a real Sysmon event 10 from a comsvcs dump of notepad (masks 0x1fffff and 0x1410, both include VM_READ). Reverted the temp rule, the Sysmon notepad entry and the dump files. Evidence: `docs/evidence/L4/s8-lsass-access-query.json`.
- Ran scenario 7 (persistence) on WS01, as `adm.it` (elevated). Two techniques, two rules. (a) `schtasks /create /tn SOCLabPersist ... /sc onlogon` makes a scheduled task (event 4698). Rule 100107 (level 12) fires on 4698 and excludes machine accounts (name ends in `$`), so the Group Policy client tasks that `WS01$` registers at boot do not alert. (b) `reg add ...\Microsoft\Windows\CurrentVersion\Run /v SOCLabRun` sets a Run key. The lab Sysmon configuration raises no event 13 for a value written under the Run key, so rule 100108 (level 10) detects the write on event 4688 (command-line auditing) instead. Both rules fired at 11:19 UTC. Two findings while testing: an identical `schtasks /create /f` overwrite logs no new event (a delete then create is needed for a fresh 4698), and a typed `Micrsft` typo put the first Run-key value under a junk key (the 4688 detection still fired, because it keys on `CurrentVersion\Run`, not the full path). Evidence: `docs/evidence/L4/s7-persistence-query.json`.

**2026-12-23**
- Ran scenario 6 (certutil download, T1105) on WS01: `certutil -urlcache -split -f http://10.10.10.1:8000/harmless.txt`. FINDING: Microsoft Defender blocked the download, and the file never arrived. But the 4688 process-creation events were logged first, so custom rule 100106 (level 10) fired on the command line at 13:50:41 UTC. The rule needed one fix: the stored command line keeps Windows escaping (doubled backslashes, escaped quotes), so the first regex (which anchored on a quote after `certutil.exe`) did not match; the rule now matches certutil via the newProcessName field and the download indicator (urlcache/verifyctl/URL) anywhere in the command line. Note: Wazuh does not ingest the Defender Operational channel, so the block is host-only; Wazuh saw the attack through 4688. Sysmon does not log event 1 for certutil here. Evidence: `docs/evidence/L4/s6-certutil-download-query.json`.
- Ran scenario 5 (encoded PowerShell) on WS01. `powershell -enc <base64>` (the payload decoded to `whoami`, benign, not blocked by Defender). Wrote custom rule 100105 (level 10): a powershell/pwsh process (Sysmon event 1) with an EncodedCommand switch followed by a base64 blob. The regex requires the base64 argument, so `-ExecutionPolicy Bypass/Unrestricted` does not match. The rule fired on the Sysmon event 1 at 13:39:18 UTC. Evidence: `docs/evidence/L4/s5-encoded-powershell-query.json`.
- Re-snapshotted DC01 as `l4-ready-honeypot` (includes svc-honey; eviladmin deleted) and deleted the old `l4-ready`.
- Ran scenario 4 (new admin) on DC01. Created `eviladmin` (event 4720) and added it to Domain Admins (event 4728). Wrote custom rule 100104 (level 12): a member added (4728/4732/4756) to a built-in privileged group, matched by the group's well-known SID so it survives a rename or a non-English system. A re-add made the rule fire at 13:23:48 UTC. Deleted the test account after. Evidence: `docs/evidence/L4/s4-privileged-group-add-query.json`.
- Ran the scenario 3 attack from KALI (`impacket-GetUserSPNs lab.local/erin.fin -request`). DC01 refused the RC4 request (status `0xe`), so the event had no service name and rule 100102 did not match; rule 100103 fired twice at 13:08:19 UTC on the refusal from 10.10.10.66. So the two rules together cover both cases: a granted request (100102) and a refused request (100103). Evidence: `docs/evidence/L4/s3-roast-detected-query.json`.
- Created the honeypot account `svc-honey` on DC01. One ordinary ticket request for it caused one alert from rule 100102 (level 12) at 13:04:00 UTC, about 1 second after the event. Other ticket requests did not cause the alert. The DC gave this ticket with RC4 (type `0x17`). Thus the earlier statement that Server 2025 has RC4 fully off is not correct. The cause of the earlier refusal (`0xe`) is not known. Evidence: `docs/evidence/L4/s3-honeypot-rule-test-query.json`.
- Wrote and deployed two rules for Scenario 3 (T1558.003). Rule 100102 (level 12): any service ticket request (event 4769) for the honeypot account `svc-honey`. Rule 100103 (level 8): a request that the DC refused with status `0xe`. The second rule is necessary because the refused event has no service name. The manager accepted the configuration and DC01 reconnected. The rules are not tested yet. Added the Sigma copies, the coverage rows and `scripts/l4-honeypot.ps1` (creates only the honeypot account, needs no password file). Attached the new delivery CD to DC01.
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
