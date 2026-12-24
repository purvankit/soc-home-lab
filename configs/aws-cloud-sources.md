# AWS log sources in Wazuh (L7)

Two sources: CloudTrail management events, and the alerts of the IIoT detection service
(a separate project) in CloudWatch Logs.

```
AWS account -> CloudTrail trail (all regions) -> S3 bucket (14 days) --+
IIoT worker (ECS Fargate) -> CloudWatch log group /ecs/iiot-worker ----+-> Wazuh aws-s3 module (polls every 5 min) -> rules
```

| File | Purpose |
|---|---|
| `configs/aws-l7.yaml` | CloudFormation: trail, private bucket, read-only IAM user `wazuh-reader` |
| `scripts/l7-wazuh-key.sh` | creates the access key and saves it in a local file, without showing it |
| `configs/aws-s3-wodle.xml` | the module block for the manager `ossec.conf` |
| `rules/local_decoder.xml` | decoder for the plain-text IIoT alert line |
| `rules/local_rules.xml` | rules 100110-100113 |

## Steps
1. Deploy the stack: `aws cloudformation deploy --stack-name soc-lab-l7 --template-file configs/aws-l7.yaml --capabilities CAPABILITY_NAMED_IAM --region ap-south-1`
2. Run `scripts/l7-wazuh-key.sh` (change the paths for your host).
3. In the compose file, mount the key folder read-only in the manager: `./config/aws:/root/.aws:ro`
4. Put the module block in the manager configuration, with the real bucket name.
5. Copy the rules and the decoder, then run `docker compose up -d wazuh.manager`.

## Decisions
- **The trail covers all regions.** AWS records a console sign-in in the region that handles it. In the test, a user of an account that works only in ap-south-1 had the sign-in recorded in eu-north-1. A trail for one region would miss it.
- **Read-only key with a small scope.** `wazuh-reader` can only read the trail bucket and one log group. Evidence: `docs/evidence/L7/wazuh-user-deny-test.txt`.
- **Two sign-in rules, not one.** A Wazuh rule cannot test "field A or field B", so root (100110) and no MFA (100111) are separate.
- **No alert for federated users.** AWS writes `MFAUsed=No` for them even if the identity provider asked for MFA.

## Remove it
Empty the bucket, delete the access key of `wazuh-reader`, then delete the stack `soc-lab-l7`.
