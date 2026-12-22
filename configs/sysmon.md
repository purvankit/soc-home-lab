# Sysmon on DC01 and WS01 (L3)

| Item | Value |
|---|---|
| Sysmon | 15.31 (Sysinternals), `Sysmon64.exe` SHA-256 `B77C0B98FC1BADCC362D2A11DF45F55361D54DC1B73B38E77D29A9BF1DEA9B5A` |
| Configuration | [SwiftOnSecurity/sysmon-config](https://github.com/SwiftOnSecurity/sysmon-config), `sysmonconfig-export.xml`, commit `1836897`, unmodified |
| Configuration SHA-256 | `055FEBC600E6D7448CDF3812307275912927A62B1F94D0D933B64B294BC87162` |
| Wazuh agent | 4.14.12, same version as the manager |

`scripts/l3-install.ps1` installs both and adds two channels to the agent's `ossec.conf`:
`Microsoft-Windows-Sysmon/Operational` and `Microsoft-Windows-PowerShell/Operational`.
The installers are not in this repository.
