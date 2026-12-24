# Attack and detection plan (detection-first)

The attacks only exist to make events to catch. For each scenario run the same loop:
**1 run the attack → 2 find the event in Wazuh → 3 write the detection rule → 4 test
(fires on the attack, silent through a 2-hour baseline) → 5 document it** in
`docs/detection-coverage.md` + a Sigma copy in `sigma/`. The detection catches the
attacker's *action*, not the *result* (e.g. the 4769 ticket request, not the crack).

All attacks run inside LabNet (10.10.10.0/24) only. Targets: DC01 (10.10.10.10),
WS01 (10.10.10.20). Attacker: KALI (10.10.10.66). Do not attack 10.10.10.1 (host)
or anything outside LabNet. Revert the target VMs to `l4-ready` after the session.

Passwords are not written here. They live only in the local secrets file.

Times are local (host clock). Wazuh stores events in UTC.

## Scenario 1 — Password spray on domain users (T1110.003)

- **Goal:** one weak password tried against all five lab users, from KALI over SMB.
- **Target:** DC01 (domain controller, lab.local).
- **Attacker command (on KALI):** NetExec SMB against DC01 with the five usernames
  and the single weak password (the one set for `erin.fin`).
- **Expected evidence (DC01 Security log):** failed logons (4625) for the users
  whose password does not match, and 4776 / 4771 credential-validation failures.
  One success (4624 type 3, and 4768/4769) for the user whose password matches —
  that overlaps Scenario 2.
- **Wazuh query:** `data.win.system.eventID:(4625 OR 4776)` around the run window,
  grouped by target user.

| Field | Value |
|---|---|
| Time started | 2026-12-23 14:55 local / 09:25 UTC |
| Time ended | 2026-12-23 14:58 local / 09:28 UTC |
| Evidence | `docs/evidence/L4/s1-spray-query.json`, `s1-spray-dashboard.png` |

**Result:** Spray landed on DC01. Four failed logons (4625, rule 60122, level 5)
for `alice.it`, `bob.it`, `carol.fin`, `dave.fin` at 09:27:28–09:27:34 UTC, all
from 10.10.10.66, logon type 3, subStatus `0xc000006a` (bad password). Matching
four 4776 NTLM validation failures. One success for `erin.fin` (4624, overlaps
Scenario 2). NetExec reported "NETBIOS timed out" for the four failures — that was
its post-auth SMB session cleanup on a slow VM, not an auth failure; the 4625/4776
events confirm the attempts reached the DC. Authentication was **NTLM** (4625/4776),
not Kerberos pre-auth (4771), as the notes anticipated.

- **Detection:** rule **100100** (level 10, T1110.003) — 3+ distinct users fail
  (4625) from one source in 5 min (`same_field` ipAddress, `different_field`
  targetUserName). Fired on the live spray from 10.10.10.66 (2026-12-23). Evidence:
  `docs/evidence/L4/s1-s2-rules-fired-query.json`. Sigma: `sigma/100100_spray.yml`; coverage row done; baseline clean (~4 h, 2026-12-24).

## Scenario 2 — Spray succeeds (T1078, T1110)

- **Goal:** show the spray found a valid password and the correlation of failures
  then a success from one source. **Shares the single NetExec run of Scenario 1**
  (no separate command); `erin.fin` holds the weak password.
- **Target:** DC01.
- **Expected evidence (DC01 Security log):** 4624 type 3 success for `erin.fin`
  from 10.10.10.66, right after the four 4625 failures from the same source.
- **Wazuh query:** `agent.name:DC01 and data.win.eventdata.ipAddress:10.10.10.66
  and data.win.system.eventID:(4625 or 4624)`.

| Field | Value |
|---|---|
| Time started | 2026-12-23 14:55 local / 09:25 UTC (same run as S1) |
| Time ended | 2026-12-23 14:58 local / 09:28 UTC |
| Evidence | `docs/evidence/L4/s2-spray-success-query.json`, `s2-spray-success-dashboard.png` |

**Result:** Correlation confirmed. From 10.10.10.66: 4625 failures for `alice.it`
(09:27:28), `bob.it` (09:27:30), `carol.fin` (09:27:32), `dave.fin` (09:27:34),
then a 4624 type-3 NTLM **success for `erin.fin` at 09:27:36** (rule 92652, level 6)
— four failures then a success, same source, inside 8 seconds. An `ANONYMOUS LOGON`
(4624) at 09:27:28 from the same IP is NetExec's initial null-session probe
(`Null Auth:True`). This is the basis for the correlation rule, the active response
(Wazuh blocks KALI), and IR-001.

- **Detection:** rule **100101** (level 12, T1078/T1110) — a successful remote logon
  (92652/4624) from a source that tripped 100100 within 5 min; triggers the L6 active
  response. **Tuning:** excludes ANONYMOUS LOGON and machine accounts — NetExec's
  null-session probe first fired a false positive on ANONYMOUS LOGON; after tuning it
  fires only on the real user (fired on `erin.fin`, 2026-12-23). Evidence:
  `docs/evidence/L4/s1-s2-rules-fired-query.json`. Sigma: `sigma/100101_spray_succeeded.yml`; coverage row done; baseline clean (~4 h, 2026-12-24).

## Scenario 3 — Kerberoasting `svc-sql` (T1558.003)

Detection-first: a Kerberoast logs **Event 4769** on the DC the instant the attacker
requests the service ticket. That request is what we detect — not the offline crack,
which happens on the attacker's machine and we never see. The rule is the same whether
the ticket is RC4 or AES, and whether the crack ever succeeds.

- **Attacker command (KALI):** `impacket-GetUserSPNs lab.local/erin.fin -dc-ip 10.10.10.10 -request`
  (one run, whatever encryption type comes back). Save the terminal output to
  `docs/evidence/L4/s3-kerberoast-output.txt` (no password; redact any hash line).
- **Expected evidence (DC01):** Event 4769 for a service account (an SPN account, not
  a machine account) from 10.10.10.66. On this DC the request also returns
  `KDC_ERR_ETYPE_NOSUPP` (Impacket asks for RC4, which is off) — recorded as
  `docs/evidence/L4/s3-rc4-refused-on-aes-default.json`. The 4769 request is logged
  either way, and that is the detection.
- **One line of context (for the report):** modern AD uses AES, which resists
  cracking; RC4 is the real-world misconfiguration risk. (No RC4 enable/disable steps,
  no crack timing.)

**Honeypot SPN for a clean detection:** a decoy service account `svc-honey` with an SPN
that no real service ever uses, created by `scripts/l4-honeypot.ps1` (SPN set, no
logon use). Any 4769 for it is malicious, so the rule is near zero false positives. The
roast command requests all SPNs, so it pulls `svc-honey` too.

**Detection (deliverables):**
- Rule **100102** (level 12): any 4769 that names the honeypot `svc-honey`.
- Rule **100103** (level 8): a 4769 refused with status `0xe`, not from the DC itself. The
  refused event has no service name, so 100102 cannot match it.
- Both are deployed. 100102 fired on one ordinary test request from DC01 (2026-12-23 13:04:00
  UTC, `docs/evidence/L4/s3-honeypot-rule-test-query.json`). The attack run is under Result.
  The DC issued that ticket with RC4 (`0x17`), so RC4 is not fully off on this DC.

**Result:** The live roast from KALI was refused by the DC (status `0xe`, no service name),
so 100102 stayed silent and **100103 fired twice** on the refusal from 10.10.10.66
(13:08:19 UTC). The granted/refused pair of rules covers both outcomes. Evidence:
`docs/evidence/L4/s3-roast-detected-query.json`. Sigma copies `sigma/100102_*.yml`, `sigma/100103_*.yml`;
  rows in `docs/detection-coverage.md`.
- **False positives / tuning:** legitimate service tickets for service accounts happen
  in normal use, so a bare "4769 for a service account" rule is noisy. Tuning chosen:
  (a) the honeypot SPN, never used legitimately → any request is suspicious; and
  (b) exclude machine accounts (`*$`). A volume/rare-account correlation is a fallback.

| Field | Value |
|---|---|
| Time started | 2026-12-23 18:38 local / 13:08 UTC |
| Time ended | 2026-12-23 18:38 local / 13:08 UTC |
| Evidence | `docs/evidence/L4/s3-roast-detected-query.json`, `s3-honeypot-rule-test-query.json`, `s3-rc4-refused-on-aes-default.json` |

## Scenario 4 — Account added to a privileged group (T1136.002, T1098)

- **Goal:** create a user and add it to a built-in privileged group — the action that
  turns a foothold into domain-level control.
- **Target / where run:** DC01, in an elevated prompt as a domain admin (`adm.it`).
- **Commands (DC01):** `net user eviladmin <pw> /add /domain` then
  `net group "Domain Admins" eviladmin /add /domain`. Cleanup after: remove from the
  group and `net user eviladmin /del /domain`.
- **Expected evidence (DC01 Security log):** 4720 (user created), 4728 (member added to
  a global group). The add to Domain Admins carries the group's well-known SID (ends
  `-512`).
- **Wazuh query:** `data.win.system.eventID:(4720 OR 4728 OR 4732 OR 4756)`.

| Field | Value |
|---|---|
| Time started | 2026-12-23 18:53 local / 13:23 UTC |
| Time ended | 2026-12-23 ~18:55 local (account deleted after the test) |
| Evidence | `docs/evidence/L4/s4-privileged-group-add-query.json` |

**Result:** `eviladmin` created (4720) and added to Domain Admins (4728). A re-add made
rule **100104** fire at 13:23:48 UTC. The test account was removed from the group and
deleted (confirmed by a 4726 account-deleted event). Note: an accidental
`net group "domain admins" del domain` (no slashes) did nothing harmful — Domain Admins
is a protected built-in group and cannot be deleted; the only effect was a 4729 removing
`eviladmin` from the group.

- **Detection:** rule **100104** (level 12, T1136.002/T1098) — a member added
  (4728/4732/4756) to a built-in privileged group, matched by the group's well-known SID
  (`-512/-519/-518/-544/-516/-517/-520`) so it survives a rename or a non-English system.
  Sigma: `sigma/100104_privileged_group_add.yml`; coverage row done; baseline clean (~4 h, 2026-12-24).

## Scenario 5 — Encoded PowerShell (T1059.001)

- **Goal:** run a PowerShell command hidden in a base64 `-EncodedCommand` blob — the
  common obfuscation that hides a payload from a casual look.
- **Target / where run:** WS01, as a normal user (`alice.it`).
- **Command (WS01):** `powershell -enc <base64>` where the blob decodes to a benign
  command (`whoami`). Payload is harmless; the detection is the obfuscation, not the result.
- **Expected evidence (WS01):** Sysmon event 1 (process create) for powershell.exe with
  the `-enc` switch and the base64 argument; also 4104 script-block logging.
- **Wazuh query:** Sysmon event 1 where image is powershell and the command line has
  `-enc`/`-EncodedCommand` + a base64 string.

| Field | Value |
|---|---|
| Time started | 2026-12-23 19:09 local / 13:39 UTC |
| Time ended | 2026-12-23 19:09 local / 13:39 UTC |
| Evidence | `docs/evidence/L4/s5-encoded-powershell-query.json` |

**Result:** The encoded command ran (Defender did not block the benign payload). Rule
**100105** fired on the Sysmon event 1 at 13:39:18 UTC. First check returned 0 alerts —
a too-early query, not a miss; a re-query showed the match.

- **Detection:** rule **100105** (level 10, T1059.001) — a powershell/pwsh process
  (Sysmon event 1) with `-e`/`-enc`/`-EncodedCommand` followed by a base64 blob. The regex
  requires the base64 argument, so `-ExecutionPolicy Bypass/Unrestricted` does not match.
  Sigma: `sigma/100105_encoded_powershell.yml`; coverage row done; baseline clean (~4 h, 2026-12-24).

## Scenario 6 — File download with certutil (T1105)

- **Goal:** use the built-in `certutil` as a file downloader (a living-off-the-land
  technique) to pull a file from a web server.
- **Target / where run:** WS01, as a normal user (`alice.it`).
- **Command (WS01):** `certutil -urlcache -split -f http://<host>/harmless.txt`.
- **Expected evidence (WS01):** 4688 process creation for certutil.exe with the download
  command line. (Sysmon does not log event 1 for certutil here, so 4688 is the source.)
- **Wazuh query:** `data.win.eventdata.newProcessName:*certutil.exe*` with the command line.

| Field | Value |
|---|---|
| Time started | 2026-12-23 19:20 local / 13:50 UTC |
| Time ended | 2026-12-23 19:20 local / 13:50 UTC |
| Evidence | `docs/evidence/L4/s6-certutil-download-query.json` |

**Result + finding:** Microsoft Defender **blocked** the download (access denied), and the
file never arrived — recorded as a finding, not a failure. The 4688 events were logged
first, so rule **100106** fired on the command line at 13:50:41 UTC. Defender's Operational
channel is not ingested by Wazuh, so the block is host-only; Wazuh saw the attack through
4688. One rule fix was needed: WS01 stores command lines with doubled backslashes and
escaped quotes, so the first regex (which anchored a quote right after `certutil.exe`) did
not match; the rule now matches certutil on the `newProcessName` field and the download
indicator (`urlcache`/`verifyctl`/a URL) anywhere in the command line.

- **Detection:** rule **100106** (level 10, T1105). Sigma: `sigma/100106_certutil_download.yml`;
  coverage row done; baseline clean (~4 h, 2026-12-24).

## Scenario 7 — Persistence: scheduled task + Run key (T1053.005, T1547.001)

- **Goal:** set two autostart footholds — a scheduled task and a Run-key value — that
  re-launch at logon.
- **Target / where run:** WS01, in an elevated prompt as `adm.it`.
- **Commands (WS01):**
  `schtasks /create /tn "SOCLabPersist" /tr "cmd.exe /c echo soclab" /sc onlogon /f`
  and `reg add "HKCU\Software\Microsoft\Windows\CurrentVersion\Run" /v SOCLabRun /t REG_SZ /d "cmd.exe /c echo soclab" /f`.
  (Both run a harmless `echo`.)
- **Expected evidence (WS01):** 4698 (scheduled task created) for the task; 4688 for the
  `reg.exe add` to the Run key.
- **Wazuh query:** `data.win.system.eventID:4698` and 4688 for `reg.exe`.

| Field | Value |
|---|---|
| Time started | 2026-12-24 (fires at 11:19 UTC) |
| Time ended | 2026-12-24 11:19 UTC |
| Evidence | `docs/evidence/L4/s7-persistence-query.json` |

**Result:** both rules fired at 11:19 UTC. **Two findings while testing:** (a) an identical
`schtasks /create /f` overwrite logs **no** new event — a delete then create is needed for
a fresh 4698; (b) the SwiftOnSecurity Sysmon config raises **no** event 13 for a value
written under the Run key, so the Run-key detection uses 4688 (command-line auditing), not
Sysmon 13.

- **Detection:** rule **100107** (level 12, T1053.005) — 4698 by a user account (machine
  accounts `*$` excluded, so the Group Policy client tasks a workstation registers at boot
  do not alert). Rule **100108** (level 10, T1547.001) — `reg.exe` runs an `add` to a
  `...\CurrentVersion\Run` key. Sigma: `sigma/100107_scheduled_task_persistence.yml`,
  `sigma/100108_runkey_persistence.yml`; coverage rows done; baseline clean (~4 h, 2026-12-24).

## Scenario 8 — LSASS memory access / credential dump (T1003.001)

- **Goal:** read LSASS process memory (where Windows holds credential material) — the
  classic credential-dump step.
- **Target / where run:** WS01, in an elevated prompt as `adm.it`.
- **Command (WS01):** `rundll32 C:\Windows\System32\comsvcs.dll, MiniDump <lsass_pid> <file> full`.
- **Expected evidence (WS01):** Sysmon event 10 (ProcessAccess) targeting lsass.exe with an
  access mask that includes PROCESS_VM_READ.
- **Wazuh query:** Sysmon event 10 where targetImage is lsass.exe.

| Field | Value |
|---|---|
| Time started | 2026-12-24 (attack ~11:5x UTC; validation 12:42 UTC) |
| Time ended | 2026-12-24 12:42 UTC |
| Evidence | `docs/evidence/L4/s8-lsass-access-query.json` |

**Result + findings (both defensive wins):** (a) Microsoft Defender (ASR) blocked the
rundll32/comsvcs dump **before** the handle opened, so no Sysmon event 10 was produced at
all; (b) LSASS runs as a Protected Process with a **UEFI lock** (`RunAsPPL` and
`RunAsPPLBoot` = `0x2`), so even an elevated Task Manager dump of lsass was denied. The
attack cannot touch LSASS memory to make telemetry — strong defense-in-depth.

Because the real attack makes no event — and `wazuh-logtest` cannot reproduce the
`windows_eventchannel` decoder that Windows rules need — rule 100109's logic was validated
**live** with a target-swapped clone: a temporary rule 100199 (identical to 100109 but
targeting `notepad.exe`) fired twice on a real Sysmon event 10 from a comsvcs dump of
notepad (masks `0x1fffff` and `0x1410`, both include VM_READ). The temp rule, the Sysmon
notepad entry and the dump files were all reverted.

- **Detection:** rule **100109** (level 12, T1003.001) — Sysmon event 10 where the target
  is lsass.exe and the granted access includes PROCESS_VM_READ (the 0x10 bit), excluding
  Defender's MsMpEng. First version over-fired on benign svchost query access (mask 0x1000);
  fixed to a positive VM_READ match, which is baseline-clean. Sigma:
  `sigma/100109_lsass_memory_access.yml`; coverage row done; baseline clean (~4 h, 2026-12-24).
