#!/usr/bin/env bash
# L7: create the access key of the read-only IAM user `wazuh-reader` and save it
# directly in the Wazuh configuration folder (local only, outside this repo).
# The script never prints the secret. Run it in WSL, after: aws login --profile iiot
set -euo pipefail
export AWS_PROFILE="${AWS_PROFILE:-iiot}" AWS_REGION=ap-south-1
IAM_USER=wazuh-reader
DIR=/mnt/e/soc-lab-vms/wazuh-docker/single-node/config/aws
FILE="$DIR/credentials"

if [ -s "$FILE" ]; then echo "STOP: $FILE exists already. Nothing changed."; exit 1; fi
n=$(aws iam list-access-keys --user-name "$IAM_USER" --query 'length(AccessKeyMetadata)' --output text)
if [ "$n" != 0 ]; then echo "STOP: $IAM_USER has $n key(s) already. Nothing changed."; exit 1; fi

# Prove that the file can be written before the key exists: AWS shows a secret only once.
mkdir -p "$DIR"
: > "$FILE"

out=$(aws iam create-access-key --user-name "$IAM_USER" \
  --query '[AccessKey.AccessKeyId,AccessKey.SecretAccessKey]' --output text)
read -r id secret <<< "$out"
printf '[wazuh]\naws_access_key_id = %s\naws_secret_access_key = %s\nregion = ap-south-1\n' "$id" "$secret" > "$FILE"
echo "OK: key of $IAM_USER saved."
