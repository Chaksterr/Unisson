#!/usr/bin/env bash
# Crée le workflow Databricks à partir de unisson_pipeline.json, ou le met à jour s'il existe déjà
# (la mise à jour conserve l'historique des exécutions).
# Usage : ./workflows/create_job.sh   (depuis la racine du dépôt)
set -euo pipefail
PROFILE="${PROFILE:-unisson}"
ME=$(databricks current-user me -p "$PROFILE" -o json | jq -r .userName)
CLUSTER_ID=$(cd terraform && terraform output -raw cluster_id)
SETTINGS=$(sed -e "s#__USER__#$ME#g" -e "s#__CLUSTER_ID__#$CLUSTER_ID#g" workflows/unisson_pipeline.json)

JOB_ID=$(databricks jobs list -p "$PROFILE" -o json | jq -r '[.[]? | select(.settings.name=="unisson-pipeline") | .job_id][0] // empty')
if [ -n "$JOB_ID" ]; then
  databricks jobs reset --json "$(jq -n --argjson id "$JOB_ID" --argjson s "$SETTINGS" '{job_id: $id, new_settings: $s}')" -p "$PROFILE"
  echo "Workflow mis à jour : job_id = $JOB_ID"
else
  databricks jobs create --json "$SETTINGS" -p "$PROFILE" -o json | jq -r '"Workflow créé : job_id = \(.job_id)"'
fi
