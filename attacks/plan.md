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
  `docs/evidence/L4/s1-s2-rules-fired-query.json`. Sigma: `sigma/100100_spray.yml`; coverage row done; 2-hour baseline pending.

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
  `docs/evidence/L4/s1-s2-rules-fired-query.json`. Sigma: `sigma/100101_spray_succeeded.yml`; coverage row done; 2-hour baseline pending.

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
that no real service ever uses, created by `scripts/l2-ad-populate.ps1` (SPN set, no
logon use). Any 4769 for it is malicious, so the rule is near zero false positives. The
roast command requests all SPNs, so it pulls `svc-honey` too.

**Detection (deliverables):**
- Wazuh rule in `rules/local_rules.xml` (ID ≥ 100000, T1558.003): fire on 4769 where
  the target is a service account (has an SPN; exclude machine accounts ending in `$`);
  strongest variant fires on any 4769 for the honeypot SPN. Description + level.
- Sigma copy in `sigma/`; row in `docs/detection-coverage.md`.
- **False positives / tuning:** legitimate service tickets for service accounts happen
  in normal use, so a bare "4769 for a service account" rule is noisy. Tuning chosen:
  (a) the honeypot SPN, never used legitimately → any request is suspicious; and
  (b) exclude machine accounts (`*$`). A volume/rare-account correlation is a fallback.

| Field | Value |
|---|---|
| Time started | _to fill_ |
| Time ended | _to fill_ |
| Evidence | `docs/evidence/L4/s3-kerberoast-output.txt`, `s3-4769-query.json`, `s3-4769-dashboard.png`, `s3-rc4-refused-on-aes-default.json` |
