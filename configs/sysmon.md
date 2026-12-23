# Sysmon on DC01 and WS01 (L3)

| Item | Value |
|---|---|
| Sysmon | 15.31 (Sysinternals), `Sysmon64.exe` SHA-256 `B77C0B98FC1BADCC362D2A11DF45F55361D54DC1B73B38E77D29A9BF1DEA9B5A` |
| Configuration | [SwiftOnSecurity/sysmon-config](https://github.com/SwiftOnSecurity/sysmon-config), `sysmonconfig-export.xml`, commit `1836897`, with one lab change (below) |
| Configuration SHA-256 (upstream) | `055FEBC600E6D7448CDF3812307275912927A62B1F94D0D933B64B294BC87162` |
| Configuration SHA-256 (lab copy) | `C17C30D27FE270F93E19978C5AE0E65548CD5A7B9A7812179BAD889EC22956C1` |
| Wazuh agent | 4.14.12, same version as the manager |

`scripts/l3-install.ps1` installs both and adds two channels to the agent's `ossec.conf`:
`Microsoft-Windows-Sysmon/Operational` and `Microsoft-Windows-PowerShell/Operational`.
The installers are not in this repository.

## Lab change (L4, 2026-12-23)
The upstream config leaves the Sysmon event 10 (ProcessAccess) section empty, so access to process memory is not logged. For attack scenario 8 (credential dumping, MITRE T1003.001) one rule was added:

```xml
<ProcessAccess onmatch="include">
  <TargetImage condition="image">lsass.exe</TargetImage>
</ProcessAccess>
```

This logs every open handle to `lsass.exe`. It can be noisy, so the L5 detection rule narrows it by `GrantedAccess` (for example `0x1410`, `0x1010`, `0x143a`) and by a known-good `SourceImage` list. Re-apply with `Sysmon64.exe -c sysmonconfig.xml` (the L3 installer does this).
