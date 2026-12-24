# SOC Home Lab

> **Work in progress.** Milestones L0 to L3 are passed. **L4** (attack simulation) is in progress. Details: [`logs.md`](logs.md).

A small company network built at home, attacked on purpose and monitored the way an entry-level SOC analyst would do it. The lab is a Windows Active Directory domain with Sysmon and advanced audit logging, a Kali attacker, and a **Wazuh SIEM**. On top of it come custom detections mapped to **MITRE ATT&CK** (Wazuh rules plus Sigma), written incident reports following the NIST incident-handling phases, and an automated response. AWS CloudTrail and IIoT alert logs are added as cloud log sources.

![Lab network diagram](docs/lab-diagram.svg)

## Milestones
Each milestone ends with a **gate**: checks proven by a screenshot, a query or a file, saved in [`docs/evidence/`](docs/evidence/).

| # | Milestone | Status |
|---|---|---|
| L0 | Plan, host prep, repo | passed 2026-12-22 |
| L1 | Wazuh SIEM running | passed 2026-12-22 |
| L2 | Active Directory domain (`lab.local`) | passed 2026-12-22 |
| L3 | Telemetry (Wazuh agents, Sysmon, audit policy) | passed 2026-12-23 |
| L4 | Attack simulation (8 scenarios) | passed 2026-12-24 |
| L5 | Detection engineering (≥ 8 custom rules + Sigma) | passed 2026-12-24 |
| L6 | Incident response (3 reports, 1 active response) | passed 2026-12-24 |
| L7 | Cloud and IIoT log sources | passed 2026-12-25 |
| L8 | Write-up and demo | not started |

## Repository layout
| Path | Contents |
|---|---|
| [`docs/lab-plan.md`](docs/lab-plan.md) | IP plan, machine sizing, rules of engagement |
| `docs/evidence/L<n>/` | gate evidence per milestone |
| `configs/` | WSL, Docker Compose, Wazuh agent and Sysmon configuration |
| `rules/` | custom Wazuh rules (`local_rules.xml`, IDs from 100000) |
| `sigma/` | the same detections as Sigma rules |
| `attacks/` | attack plan: scenario, command, time, expected evidence |
| `reports/` | incident reports |
| `scripts/` | helper scripts (e.g. host checks, test events) |

## Ethics and scope
Every attack in this repo runs **only inside an isolated VirtualBox NAT network (10.10.10.0/24) against machines I own**. The one exception is the L7 cloud test: a test sign-in and three forged sensor messages, sent to my own AWS account. Nothing here is aimed at, or should be used against, systems you don't own or aren't authorised to test. Credentials in this lab are throwaway lab values and are never committed.
