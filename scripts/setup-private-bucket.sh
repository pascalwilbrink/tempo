#!/usr/bin/env bash
# One-time setup for the timesheet export:
#   1. a private bucket for the OpenValue xlsx template (which already
#      contains the logo and your signature), and
#   2. a dedicated service account the Cloud Functions run as, with only
#      the access they need (template read, Firestore, export uploads and
#      sending push notifications).
# The app and the public repo never see the template.
#
# Run it yourself, signed in with `gcloud auth login` as a project owner:
#   bash scripts/setup-private-bucket.sh
#
# Safe to re-run: steps that are already done are skipped or repeated
# harmlessly.
#
# Keep this file ASCII-only and write variables as ${NAME}: macOS's bash 3.2
# can read a non-ASCII character right after a variable as part of its
# name, which `set -u` then reports as unbound.
set -euo pipefail

PROJECT_ID="${PROJECT_ID:-tempo-76169}"
BUCKET="${BUCKET:-gs://${PROJECT_ID}-private}"
APP_BUCKET="${APP_BUCKET:-gs://${PROJECT_ID}.firebasestorage.app}"
LOCATION="${LOCATION:-europe-west4}"
SA_NAME="${SA_NAME:-tempo-functions}"
FUNCTIONS_SA="${SA_NAME}@${PROJECT_ID}.iam.gserviceaccount.com"

# 1. The functions' own service account (instead of the default compute
#    account, which doesn't exist until Compute Engine is enabled and has
#    the broad Editor role when it does).
if gcloud iam service-accounts describe "${FUNCTIONS_SA}" --project="${PROJECT_ID}" >/dev/null 2>&1; then
  echo "Service account ${FUNCTIONS_SA} already exists; skipping creation."
else
  echo "Creating service account ${FUNCTIONS_SA}..."
  gcloud iam service-accounts create "${SA_NAME}" \
    --project="${PROJECT_ID}" \
    --display-name="Tempo Cloud Functions"
fi

# 2. The private template bucket.
if gcloud storage buckets describe "${BUCKET}" --project="${PROJECT_ID}" >/dev/null 2>&1; then
  echo "Bucket ${BUCKET} already exists; skipping creation."
else
  echo "Creating ${BUCKET} in ${LOCATION} (project ${PROJECT_ID})..."
  gcloud storage buckets create "${BUCKET}" \
    --project="${PROJECT_ID}" \
    --location="${LOCATION}" \
    --uniform-bucket-level-access \
    --public-access-prevention
fi

echo "Turning on versioning (keeps old versions when you replace the template)..."
gcloud storage buckets update "${BUCKET}" --versioning

# 3. Exactly the access the export needs.
echo "Granting the functions read access to the template bucket..."
gcloud storage buckets add-iam-policy-binding "${BUCKET}" \
  --member="serviceAccount:${FUNCTIONS_SA}" \
  --role="roles/storage.objectViewer"

echo "Granting the functions access to Firestore (read entries, record files)..."
gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
  --member="serviceAccount:${FUNCTIONS_SA}" \
  --role="roles/datastore.user" \
  --condition=None

echo "Granting the functions permission to write exports to ${APP_BUCKET}..."
gcloud storage buckets add-iam-policy-binding "${APP_BUCKET}" \
  --member="serviceAccount:${FUNCTIONS_SA}" \
  --role="roles/storage.objectCreator"

echo "Granting the functions permission to send push notifications (FCM)..."
gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
  --member="serviceAccount:${FUNCTIONS_SA}" \
  --role="roles/firebasecloudmessaging.admin" \
  --condition=None

cat <<MSG

Done. Upload the template (logo and signature included) with:
  gcloud storage cp urenverantwoording.xlsx ${BUCKET}/templates/openvalue/urenverantwoording.xlsx
MSG
