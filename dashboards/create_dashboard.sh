#!/usr/bin/env bash
# Crée et publie le dashboard AI/BI à partir de dashboards/unisson.lvdash.json.
# Usage : ./dashboards/create_dashboard.sh <warehouse_id>   (depuis la racine du dépôt)
#         databricks warehouses list -p unisson   → pour trouver l'identifiant du SQL Warehouse
set -euo pipefail
PROFILE="${PROFILE:-unisson}"
WAREHOUSE_ID="$1"
ME=$(databricks current-user me -p "$PROFILE" -o json | jq -r .userName)

BODY=$(jq -n --rawfile d dashboards/unisson.lvdash.json --arg p "/Users/$ME/unisson" --arg w "$WAREHOUSE_ID" \
  '{display_name: "Unisson · Airbnb Paris", warehouse_id: $w, parent_path: $p, serialized_dashboard: $d}')
ID=$(databricks lakeview create --json "$BODY" -p "$PROFILE" -o json | jq -r .dashboard_id)
databricks lakeview publish "$ID" --json "{\"warehouse_id\": \"$WAREHOUSE_ID\", \"embed_credentials\": true}" -p "$PROFILE" > /dev/null
echo "Dashboard publié : $ID"
