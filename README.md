# SOC Home Lab

A small company network on one laptop. I attack it on purpose, then detect each attack the way a security operations centre (SOC) analyst would.

**The problem.** A company's computers write thousands of log lines a day, and an attack is only a few of them. Someone has to collect the logs, write rules that find those few lines, and know what to do when a rule fires. This lab practises all three steps, with a proof for each one.

**The result in short**
- **13 custom detection rules**, each mapped to [MITRE ATT&CK](https://attack.mitre.org/) (the public catalogue of attacker techniques) and each with a copy in Sigma, a format that other security tools can use.
- **3 incident reports** that follow the NIST incident-handling phases.
- **1 automatic response**: when a password attack succeeds, the attacker's address is blocked without a person.
- **Cloud logs too**: AWS sign-ins and alerts from an industrial-IoT service arrive in the same place as the Windows logs.

## How it works

![Lab network diagram](docs/lab-diagram.svg)

| Part | What it does |
|---|---|
| **DC01** (Windows Server 2025) | The domain controller: it checks every sign-in for the company `lab.local` |
| **WS01** (Windows 11) | An employee's computer |
| **KALI** (Kali Linux) | The attacker. It is on only during attacks |
| **Wazuh** (in Docker) | The SIEM: it collects all logs, applies the rules and shows the alerts |
| **AWS** | Sends sign-in records (CloudTrail) and IIoT alerts to Wazuh |

Each attack goes through the same loop: **run the attack → find its events → write the rule → prove that the rule fires → check that it stays silent on normal activity → document it.**

## One attack, from start to finish

A *password spray* tries one common password on many accounts, so that no account is locked. This is what the first one looked like in Wazuh: one address, many users, two seconds apart. The last name, `erin.fin`, is the account that had the weak password.

![Password spray in the Wazuh dashboard](docs/evidence/L4/s2-spray-success-dashboard.png)

On that first run nothing above a low-level alert appeared. I wrote rules 100100 and 100101 from these events and later ran the attack again (2026-12-24, times in UTC):

| Time | What happened |
|---|---|
| 17:49:39.9 | Rule **100100**: password spray from 10.10.10.66 |
| 17:49:44.5 | Rule **100101**: the spray succeeded for one account |
| 17:49:46.3 | DC01 blocks the attacker's address, **1.8 s** after the alert |
| 17:52:46.5 | DC01 removes the block after **180.2 s**, as configured |

The full story, with the analysis and what a real company should do next, is in [IR-001](reports/IR-001.md).

## Detection matrix

| Rule | Detects | ATT&CK | Log source | How it was proven |
|---|---|---|---|---|
| 100100 | Password spray | T1110.003 | Windows Security 4625 | live attack |
| 100101 | Spray that succeeded (correlation) | T1078, T1110 | Windows Security 4624 | live attack |
| 100102 | Kerberoasting of a decoy account | T1558.003 | Windows Security 4769 | live test request |
| 100103 | Kerberoasting refused by the server | T1558.003 | Windows Security 4769 | live attack |
| 100104 | New member in a privileged group | T1136.002, T1098 | Windows Security 4728 / 4732 / 4756 | live attack |
| 100105 | Encoded PowerShell command | T1059.001 | Sysmon 1 | live attack |
| 100106 | File download with `certutil` | T1105 | Windows Security 4688 | live attack |
| 100107 | Persistence: scheduled task | T1053.005 | Windows Security 4698 | live attack |
| 100108 | Persistence: registry Run key | T1547.001 | Windows Security 4688 | live attack |
| 100109 | Reading passwords from LSASS memory | T1003.001 | Sysmon 10 | copy of the rule with a harmless target (see Limits) |
| 100110 | AWS root sign-in | T1078.004 | CloudTrail | sample events only |
| 100111 | AWS sign-in without MFA | T1078.004 | CloudTrail | live test sign-in |
| 100113 | High or critical IIoT alert | T1078 | CloudWatch Logs | live attack on my own service |

Logic, false positives and tuning of each rule: [`docs/detection-coverage.md`](docs/detection-coverage.md). Rules: [`rules/local_rules.xml`](rules/local_rules.xml). Sigma copies: [`sigma/`](sigma/). To see the coverage as a map, open [`docs/attack-navigator.json`](docs/attack-navigator.json) in the [ATT&CK Navigator](https://mitre-attack.github.io/attack-navigator/) (Open Existing Layer → Upload from local).

## Measured results

| Measurement | Result | Evidence |
|---|---|---|
| Test events that arrived in Wazuh | 6 of 6, each searchable in under 16 s | [L3 gate](docs/evidence/L3/gate-results.txt) |
| False alarms of rules 100100-100109 on an idle network, about 4 h | 0, while 1733 normal alerts arrived | [baseline](docs/evidence/L4/baseline-clean-query.json) |
| Alert → attacker blocked | 1.8 s | [block chain](docs/evidence/L6/ar-block-chain.json) |
| AWS sign-in without MFA → alert | 9 min 51 s (AWS delivers these logs with a delay) | [cloud rules](docs/evidence/L7/cloud-rules-fired.json) |
| IIoT attack → alert | 58.9 s | [cloud rules](docs/evidence/L7/cloud-rules-fired.json) |
| Permission checks on the read-only AWS user | 10 of 10 passed | [permission test](docs/evidence/L7/wazuh-user-deny-test.txt) |
| Wazuh memory with two computers connected | 2.09 GiB at peak | [container stats](docs/evidence/L3/docker-stats-summary.txt) |

## What I learned
- **The first version of a rule is often wrong.** Rule 100101 first fired on an anonymous connection that the attack tool opens, not on a stolen password. Rule 100109 first fired on normal Windows activity. Both were tuned and tested again.
- **A blocked attack can leave no trace.** Windows security features stopped the LSASS attack so early that no event was written.
- **A refused request hides its target.** When the server refuses a Kerberoasting request, the event has no account name, so the decoy rule cannot see it. A second rule covers that case.
- **The logs can hold secrets.** Command-line logging put a password in the SIEM in clear text ([IR-003](reports/IR-003.md)).
- **Cloud logs do not stay in your region.** AWS recorded the test sign-in in eu-north-1, although the lab uses ap-south-1. A trail for one region would miss it.

## Incident reports

| Report | Story | Severity |
|---|---|---|
| [IR-001](reports/IR-001.md) | A password spray finds a valid account | High |
| [IR-002](reports/IR-002.md) | The stolen account is used for Kerberoasting | Medium |
| [IR-003](reports/IR-003.md) | A new domain administrator, and persistence on a workstation | Critical |

[`docs/framework-mapping.md`](docs/framework-mapping.md) shows which outcomes of the **NIST Cybersecurity Framework 2.0** the lab demonstrates, and which it does not.

## Limits
- Rule **100109** has not fired on a real LSASS attack, because Windows blocked the attack. A temporary copy of the rule that watched Notepad instead fired on real events.
- Rule **100110** is tested with sample events only. I did not sign in as root on purpose.
- The baseline ran on **idle** computers with no real users, so a real company would see more false alarms. The cloud rules 100110-100113 have no baseline.
- Thresholds fit a lab with five users (for example, three failed users make a spray). A larger network needs higher values.
- Blocking by address is a short-term measure. It can also block real users who share that address ([details](configs/active-response.md)).

## Build it yourself
You need a Windows PC with 16 GB of RAM, VirtualBox and Docker Desktop. Do not run all four machines at the same time. The Windows and Wazuh versions that I used are free or trial versions.

1. **Plan.** Read [`docs/lab-plan.md`](docs/lab-plan.md): addresses, machine sizes and rules of engagement. Create the VirtualBox NAT network `10.10.10.0/24`.
2. **SIEM.** Set up Wazuh with [`configs/wazuh-setup.md`](configs/wazuh-setup.md).
3. **Domain.** Install Windows Server on DC01 and make it the domain controller of `lab.local`. Then run, in this order: `l2-dc01-fix.ps1`, `l2-ad-populate.ps1` and `l2-audit-gpo.ps1` on DC01, and `l2-ws01-join.ps1` on WS01. All are in [`scripts/`](scripts/). They read the passwords from a file `lab-secrets.ps1` that you make yourself; it is not in this repo.
4. **Logs.** Run `l3-install.ps1` on both machines ([`configs/sysmon.md`](configs/sysmon.md)), then check with `l3-test-events.ps1`.
5. **Rules.** Copy [`rules/local_rules.xml`](rules/local_rules.xml) and [`rules/local_decoder.xml`](rules/local_decoder.xml) to the Wazuh manager and restart it.
6. **Attacks.** Take snapshots, then follow [`attacks/plan.md`](attacks/plan.md).
7. **Response and cloud (optional).** [`configs/active-response.md`](configs/active-response.md) and [`configs/aws-cloud-sources.md`](configs/aws-cloud-sources.md).

## Project status
Every milestone ends with a check that is proven by a file in [`docs/evidence/`](docs/evidence/).

| # | Milestone | Status |
|---|---|---|
| L0 | Plan, host preparation, repo | passed 2026-12-22 |
| L1 | Wazuh SIEM | passed 2026-12-22 |
| L2 | Active Directory domain | passed 2026-12-22 |
| L3 | Log collection (Wazuh agents, Sysmon, audit policy) | passed 2026-12-23 |
| L4 + L5 | Attacks and detection rules (8 scenarios) | passed 2026-12-24 |
| L6 | Incident response | passed 2026-12-24 |
| L7 | Cloud and IIoT log sources | passed 2026-12-25 |
| L8 | Write-up and demo video | in progress: the video is not recorded yet |

## Ethics and scope
Every attack in this repo runs **only inside an isolated VirtualBox NAT network (10.10.10.0/24) against machines I own**. The one exception is the L7 cloud test: a test sign-in and three forged sensor messages, sent to my own AWS account. Nothing here is aimed at, or should be used against, systems you don't own or aren't authorised to test. Credentials in this lab are throwaway lab values and are never committed.
