# Detection coverage

One row per custom detection rule. Rules live in `rules/local_rules.xml` (Wazuh,
IDs from 100000) with a Sigma copy in `sigma/`. Each rule must fire on its attack and
stay silent through a 2-hour benign baseline (or the remaining noise is explained in
Tuning). Detections catch the attacker's **action**, not the result.

Status legend: `planned` → `rule written` → `fires on attack` → `baseline-clean`.

| Rule ID | Rule name | ATT&CK | Log source / event | Key fields | Detection logic | False positives | Tuning | Status |
|---|---|---|---|---|---|---|---|---|
| — | Password spray | T1110.003 | DC Security, 4625 / 4776 | targetUserName, ipAddress, subStatus | 5+ distinct users fail from one source in 5 min | help-desk resets; a broken service account | threshold + distinct-user count; exclude known hosts | planned |
| — | Spray succeeded (correlation) | T1078, T1110 | DC Security, 4625 → 4624 type 3 | ipAddress, targetUserName, logonType | failures then a success from the same source | VPN/NAT shared source IPs | time window; same-source correlation; triggers active response | planned |
| — | Kerberoasting | T1558.003 | DC Security, 4769 | targetUserName (SPN acct), serviceName | 4769 for a service account (has an SPN; exclude `*$`); strongest = any 4769 for honeypot `svc-honey` | normal service-ticket use for real service accounts | honeypot SPN (never used legitimately); exclude machine accounts | planned |
| — | New privileged-group member | T1136.002, T1098 | DC Security, 4720 / 4728 | memberName, targetGroup, subjectUser | any add to a privileged group (e.g. Domain Admins) | planned admin onboarding | alert-only; allowlist change windows | planned |
| — | Encoded PowerShell | T1059.001 | WS01, 4104 / Sysmon 1 | scriptBlockText, commandLine | `-EncodedCommand` / obfuscated command line | admin tooling that encodes commands | match encoding markers; exclude known scripts | planned |
| — | certutil download | T1105 | WS01, Sysmon 1 / 3 | image, commandLine, destinationIp | certutil with `urlcache` or a network connection | legit cert operations | require urlcache/url + network; exclude cert ops | planned |
| — | Persistence: task / Run key | T1053.005, T1547.001 | WS01, 4698 / Sysmon 13 | taskName, targetObject, image | new scheduled task or Run-key value | software installers | exclude known installers; alert on non-admin creator | planned |
| — | LSASS access | T1003.001 | WS01, Sysmon 10 | targetImage (lsass.exe), sourceImage, grantedAccess | unexpected process opening LSASS | AV/EDR, legit security tools | allowlist known security processes; grantedAccess mask | planned |

## ATT&CK Navigator layer
A layer at `docs/attack-navigator.json` highlights the techniques above for a visual
coverage map (built at write-up time).
