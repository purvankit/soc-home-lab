# Framework mapping: NIST CSF 2.0

This table maps the controls of the lab to the [NIST Cybersecurity Framework 2.0](https://nvlpubs.nist.gov/nistpubs/CSWP/NIST.CSWP.29.pdf) (CSF). The CSF describes security **outcomes**. It does not tell you which tool to use.

The mapping is a self-assessment of a home lab. It is not an audit and not a claim of compliance.

## Controls in the lab

| Function | CSF outcome | What the lab does | Evidence |
|---|---|---|---|
| **Identify** | ID.AM-01 hardware inventory; ID.AM-03 network data flows | List of machines, addresses and ports; network diagram | [`lab-plan.md`](lab-plan.md), [`lab-diagram.svg`](lab-diagram.svg) |
| **Identify** | ID.IM-02 improvements from security tests | Each attack led to a new or tuned rule, or to a written finding | [`detection-coverage.md`](detection-coverage.md), [`attacks/plan.md`](../attacks/plan.md) |
| **Protect** | PR.AA-05 access permissions with least privilege | The AWS user of Wazuh can only read one bucket and one log group: 10 of 10 permission checks passed | [`wazuh-user-deny-test.txt`](evidence/L7/wazuh-user-deny-test.txt) |
| **Protect** | PR.PS-01 configuration management | Audit policy by GPO; Sysmon, Wazuh and AWS configuration in Git | [`configs/`](../configs/), [`scripts/`](../scripts/) |
| **Protect** | PR.PS-04 log records for continuous monitoring | Windows audit policy, command lines, PowerShell 4104, Sysmon and CloudTrail all go to Wazuh | [L3 gate](evidence/L3/gate-results.txt), [`sysmon.md`](../configs/sysmon.md) |
| **Protect** | PR.IR-01 networks protected from unauthorised access | Isolated lab network; Wazuh ports open only on the host itself | [`lab-plan.md`](lab-plan.md), [`wazuh-setup.md`](../configs/wazuh-setup.md) |
| **Detect** | DE.CM-03 personnel activity; DE.CM-09 computing hardware and software | Rules 100100-100109 on sign-ins, Kerberos tickets, group changes, processes and memory access | [`local_rules.xml`](../rules/local_rules.xml) |
| **Detect** | DE.CM-06 external service providers | Rules 100110-100113 on AWS sign-ins and IIoT alerts | [`aws-cloud-sources.md`](../configs/aws-cloud-sources.md) |
| **Detect** | DE.AE-02 analysis of adverse events; DE.AE-03 correlation | Rule 100101 connects failed sign-ins with a later success from the same address | [IR-001](../reports/IR-001.md) |
| **Detect** | DE.AE-07 threat intelligence and context | Every detection has a MITRE ATT&CK technique | [`attack-navigator.json`](attack-navigator.json) |
| **Respond** | RS.MA-03 incidents categorised and prioritised | Each report has a severity and the reason for it | [`reports/`](../reports/) |
| **Respond** | RS.AN-03 analysis of what took place and the root cause | Timelines in UTC, root cause and scope in each report | [`reports/`](../reports/) |
| **Respond** | RS.MI-01 incidents are contained | Automatic block of the attacker's address 1.8 s after rule 100101, for 180 s | [`ar-block-chain.json`](evidence/L6/ar-block-chain.json) |
| **Respond** | RS.MI-02 incidents are eradicated | The test administrator account was deleted, and the persistence on WS01 was removed | [IR-003](../reports/IR-003.md) |
| **Recover** | RC.RP-05 restored assets verified, normal status confirmed | *Partly.* The machines were set back to clean snapshots. There is no separate check of the restored state | [IR-003](../reports/IR-003.md) |

## What the lab does not cover

| Area | Gap |
|---|---|
| **Govern** (GV) | No risk strategy, roles or supplier management. The rules of engagement in [`lab-plan.md`](lab-plan.md) are the only policy |
| Identify: ID.RA | No formal risk assessment. The scenarios come from common attack techniques |
| Protect: PR.AA-03 | No MFA in the domain. One account has a weak password on purpose |
| Protect: PR.AT | No security training, because the lab has no real users |
| Respond: RS.CO | No notification process. The incident reports are the only communication |
| Recover: RC.RP | No backup and restore test. Snapshots are not backups |
