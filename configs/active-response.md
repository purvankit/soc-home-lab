# Active response: block the source of a successful password spray (L6)

When rule **100101** fires (failed logons for 3 or more users, then a success, from one source address), Wazuh tells the agent on the attacked machine to block that address in Windows Firewall. After **180 seconds** it removes the block.

**Test status: passed (2026-12-24).** A spray from KALI (10.10.10.66) made rule 100101 fire; DC01 blocked the address 1.8 s later and removed the block after 180.2 s. See the result below and [`ar-block-chain.json`](../docs/evidence/L6/ar-block-chain.json).

## Configuration
The block in [`active-response-ossec.xml`](active-response-ossec.xml) goes into the manager's `ossec.conf` (for the Docker setup: `config/wazuh_cluster/wazuh_manager.conf`, then restart the manager).

| Setting | Value | Reason |
|---|---|---|
| `command` | `netsh` | The Windows script. `firewall-drop` works only on Linux |
| `location` | `local` | The block runs on the agent that reported the event (DC01) |
| `rules_id` | `100101` | Starts only when the spray **succeeded**. Rule 100100 (attempts only) stays alert-only |
| `timeout` | `180` | Short, so that the test can show the unblock. This is a lab value |

No change is necessary on the agent. Windows logon events have the address in `win.eventdata.ipAddress` and not in `srcip`. The Wazuh 4.14.12 `netsh.exe` reads both fields (checked in the source code).

## Test procedure
1. On DC01: `D:\l6-watch.ps1` ([source](../scripts/l6-watch.ps1)). It is read-only and prints the UTC time of the block and of the unblock.
2. On KALI: repeat the spray of scenario 1, then test TCP port 445 of DC01 every few seconds.
3. Expected: port 445 open, then blocked for about 180 seconds, then open again.

### Result (2026-12-24)
| Time (UTC) | Rule / action | Detail |
|---|---|---|
| 17:49:39.937 | 100100 (level 10) | Password spray from 10.10.10.66 |
| 17:49:44.495 | 100101 (level 12) | Spray succeeded for `erin.fin`; this starts the response |
| 17:49:46.276 | `netsh.exe add` (rule 657) | DC01 blocks 10.10.10.66 inbound and outbound |
| 17:52:46.504 | `netsh.exe delete` (rule 657) | DC01 removes the block |

The response ran on DC01 (the agent that reported the event), not on the manager, so the manager's `active-responses.log` stays empty; the manager records the two actions as rule 657 alerts. Measured: block started 1.8 s after the compromise alert, held 180.2 s.

## Risks in production
Automatic blocking by address is strong but risky. It can block real users who share an address (NAT, VPN), and an attacker can change address. An attacker who can use a shared or important address can also turn the block against the company. In production, start in alert-only mode, add important servers to the `white_list`, and turn on blocking only after the false-positive rate is known.

The block also does not solve the incident: the password is still stolen. See the containment steps in [IR-001](../reports/IR-001.md).
