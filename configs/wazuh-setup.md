# Wazuh SIEM setup (L1)

Wazuh **4.14.12** single-node, from the official [`wazuh-docker`](https://github.com/wazuh/wazuh-docker) repo (tag `v4.14.12`), running in Docker Desktop on WSL 2.

## Why 4.14.12 and not 5.0
5.0.0 came out on 2026-12-15. Its docs ask for 8 GB of RAM and its indexer heap defaults to 2 GB. The 4.14 line asks for 6 GB, defaults the heap to 1 GB, and ran in a 2.25 GiB peak in the L1 test. The WSL cap was 6 GB in L1 and is 4 GB from L3.

## Steps
1. `.wslconfig` caps the WSL 2 VM at 4 GB (copy in [`.wslconfig`](.wslconfig)), followed by `wsl --shutdown`. The cap was 6 GB in L1 (`MemTotal` ≈ 5.8 GiB). It was lowered before L3 because the host uses 6.5 GB when idle.
2. The repo is cloned outside this repository, because it holds certificates and passwords:
   `git clone --depth 1 --branch v4.14.12 https://github.com/wazuh/wazuh-docker.git`
3. Certificates: `docker compose -f generate-indexer-certs.yml run --rm generator`
4. Changes to `single-node/docker-compose.yml` (full diff in [`wazuh-single-node-compose.diff`](wazuh-single-node-compose.diff)):
   - All default passwords replaced. Values come from a local `.env` file (`${INDEXER_PASSWORD}`, `${DASHBOARD_PASSWORD}`, `${API_PASSWORD}`) that is never committed.
   - Every published port is bound to `127.0.0.1`. Nothing is reachable from the Wi-Fi.
   - The indexer heap stays at `-Xms1g -Xmx1g`.
   - Since L7, the AWS key folder is mounted read-only in the manager (see [`aws-cloud-sources.md`](aws-cloud-sources.md)).
5. The new `admin` and `kibanaserver` passwords are hashed with the indexer's own `hash.sh` and written into `config/wazuh_indexer/internal_users.yml` before the first start. The new API password also goes into `config/wazuh_dashboard/wazuh.yml`. These files stay local.
6. `docker compose up -d`

## Agent connectivity
In VirtualBox 7.2, LabNet's gateway `10.10.10.1` leads to the host's `127.0.0.1`, so agents use **manager address `10.10.10.1`**, ports 1514/1515. Tested from KALI: `nc -zv -w 3 10.10.10.1 1514` returns `open`. The configured `.2` loopback mapping doesn't answer.
Side effect: LabNet VMs can reach anything on the host's localhost through `10.10.10.1`, so the host is out of scope for attacks.

## Verified
- New passwords work for the indexer, API and dashboard. The old defaults return `401`.
- Data survives `docker compose down` + `up` (`docs/evidence/L1/compose-restart.txt`).
- Container memory over 30 minutes: `docs/evidence/L1/docker-stats-30min.csv`.
