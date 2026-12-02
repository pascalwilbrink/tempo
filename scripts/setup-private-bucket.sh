#!/usr/bin/env bash
# One-time setup of the private bucket holding the OpenValue xlsx template
# and signature. Only the Cloud Functions service account can read it; the
# app and the public repo never see these files.
#
# Run it yourself, signed in with `gcloud auth login` as a project owner:
#   bash scripts/setup-private-bucket.sh
set -euo pipefail

PROJECT_ID="${PROJECT_ID:-tempo-76169}"
BUCKET="${BUCKET:-gs://${PROJECT_ID}-private}"
LOCATION="${LOCATION:-europe-west4}"

PROJECT_NUMBER="$(gcloud projects describe "$PROJECT_ID" --format='value(projectNumber)')"
# 2nd-gen Cloud Functions run as the default compute service account.
FUNCTIONS_SA="${FUNCTIONS_SA:-${PROJECT_NUMBER}-compute@developer.gserviceaccount.com}"

echo "Creating $BUCKET in $LOCATION (project $PROJECT_ID)…"
gcloud storage buckets create "$BUCKET" \
  --project="$PROJECT_ID" \
  --location="$LOCATION" \
  --uniform-bucket-level-access \
  --public-access-prevention

# Keep old versions when you replace the template.
gcloud storage buckets update "$BUCKET" --versioning

echo "Granting read access to $FUNCTIONS_SA…"
gcloud storage buckets add-iam-policy-binding "$BUCKET" \
  --member="serviceAccount:$FUNCTIONS_SA" \
  --role="roles/storage.objectViewer"

cat <<MSG

Done. Upload the template and signature with:
  gcloud storage cp urenverantwoording.xlsx $BUCKET/templates/openvalue/urenverantwoording.xlsx
  gcloud storage cp signature.png          $BUCKET/templates/openvalue/signature.png
MSG
