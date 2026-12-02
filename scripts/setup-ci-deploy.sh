#!/usr/bin/env bash
# One-time setup so GitHub Actions can deploy the Cloud Functions
# (.github/workflows/deploy-functions.yml) with the service account whose
# JSON key is the FIREBASE_SERVICE_ACCOUNT secret.
#
# Run it yourself, signed in with `gcloud auth login` as a project owner,
# passing that service account's email (the key's "client_email"):
#   CI_SERVICE_ACCOUNT=github-deploy@tempo-76169.iam.gserviceaccount.com \
#     bash scripts/setup-ci-deploy.sh
#
# Safe to re-run. Keep this file ASCII-only and write variables as ${NAME}
# (see setup-private-bucket.sh for why).
set -euo pipefail

PROJECT_ID="${PROJECT_ID:-tempo-76169}"
REGION="${REGION:-europe-west4}"
FUNCTIONS_SA="${FUNCTIONS_SA:-tempo-functions@${PROJECT_ID}.iam.gserviceaccount.com}"
CI_SA="${CI_SERVICE_ACCOUNT:?Set CI_SERVICE_ACCOUNT to the deploy service account email}"

# 0. APIs the Firebase CLI uses during a deploy that CI may not enable
#    itself: Cloud Billing, to check the project is on the Blaze plan.
echo "Enabling the Cloud Billing API (the CLI checks the Blaze plan)..."
gcloud services enable cloudbilling.googleapis.com --project="${PROJECT_ID}"

# 1. Deploying and updating 2nd gen functions (Cloud Run underneath, with
#    their invoker permissions), the reminder schedule, and the API checks
#    the Firebase CLI does first.
for role in \
  roles/cloudfunctions.admin \
  roles/run.admin \
  roles/cloudscheduler.admin \
  roles/serviceusage.serviceUsageConsumer \
  roles/artifactregistry.reader; do
  echo "Granting ${role} to ${CI_SA}..."
  gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
    --member="serviceAccount:${CI_SA}" \
    --role="${role}" \
    --condition=None \
    --quiet >/dev/null
done

# 1b. Project info the Firebase CLI reads first (adminSdkConfig and the
#     project itself), as a custom role: the predefined role with it
#     (Firebase Viewer) also reads Firebase product data. (The Storage
#     rules name their bucket through a target in .firebaserc, so the CLI
#     doesn't look up the default bucket, which CI can't.)
ROLE_ID="tempoCiDeploy"
ROLE_PERMISSIONS="firebase.projects.get,resourcemanager.projects.get"
if gcloud iam roles describe "${ROLE_ID}" --project="${PROJECT_ID}" >/dev/null 2>&1; then
  echo "Updating custom role ${ROLE_ID}..."
  gcloud iam roles update "${ROLE_ID}" --project="${PROJECT_ID}" \
    --permissions="${ROLE_PERMISSIONS}" --quiet >/dev/null
else
  echo "Creating custom role ${ROLE_ID}..."
  gcloud iam roles create "${ROLE_ID}" --project="${PROJECT_ID}" \
    --title="Tempo CI deploy" \
    --description="Project info the Firebase CLI reads when deploying functions" \
    --permissions="${ROLE_PERMISSIONS}" --stage=GA --quiet >/dev/null
fi
gcloud projects add-iam-policy-binding "${PROJECT_ID}" \
  --member="serviceAccount:${CI_SA}" \
  --role="projects/${PROJECT_ID}/roles/${ROLE_ID}" \
  --condition=None \
  --quiet >/dev/null

# 2. Deploying functions that run as the functions' own service account,
#    built by Cloud Build as the Compute Engine default account (the build
#    service account when none is set). The Firebase CLI also checks for
#    this on the App Engine default account before every functions deploy,
#    although no function runs as it. Accounts that don't exist are skipped.
APPSPOT_SA="${PROJECT_ID}@appspot.gserviceaccount.com"
PROJECT_NUMBER="$(gcloud projects describe "${PROJECT_ID}" --format='value(projectNumber)')"
COMPUTE_SA="${PROJECT_NUMBER}-compute@developer.gserviceaccount.com"
for sa in "${FUNCTIONS_SA}" "${COMPUTE_SA}" "${APPSPOT_SA}"; do
  if ! gcloud iam service-accounts describe "${sa}" --project="${PROJECT_ID}" >/dev/null 2>&1; then
    echo "No ${sa}; skipping."
    continue
  fi
  echo "Letting ${CI_SA} act as ${sa} for deploys..."
  gcloud iam service-accounts add-iam-policy-binding "${sa}" \
    --project="${PROJECT_ID}" \
    --member="serviceAccount:${CI_SA}" \
    --role="roles/iam.serviceAccountUser" \
    --quiet >/dev/null
done

# 3. The cleanup policy for old function images, which the Firebase CLI
#    otherwise sets up itself (and that needs more access than CI has).
#    Same policy as `firebase functions:artifacts:setpolicy`: keep 1 day.
REPO="gcf-artifacts"
if ! gcloud artifacts repositories describe "${REPO}" \
  --project="${PROJECT_ID}" --location="${REGION}" >/dev/null 2>&1; then
  echo "No ${REPO} repository in ${REGION} yet: deploy the functions once by hand, then re-run this."
elif gcloud artifacts repositories describe "${REPO}" \
  --project="${PROJECT_ID}" --location="${REGION}" \
  --format="value(cleanupPolicies)" | grep -q "firebase-functions-cleanup"; then
  echo "Cleanup policy already set on ${REPO}."
else
  echo "Setting the cleanup policy on ${REPO}..."
  POLICY_FILE="$(mktemp)"
  trap 'rm -f "${POLICY_FILE}"' EXIT
  cat > "${POLICY_FILE}" <<'JSON'
[{"name": "firebase-functions-cleanup", "action": {"type": "Delete"}, "condition": {"tagState": "any", "olderThan": "86400s"}}]
JSON
  gcloud artifacts repositories set-cleanup-policies "${REPO}" \
    --project="${PROJECT_ID}" --location="${REGION}" \
    --policy="${POLICY_FILE}" --no-dry-run
fi

cat <<MSG

Done. Pushes to main that change functions/ now deploy them
(.github/workflows/deploy-functions.yml). To deploy right away, run the
"Deploy Cloud Functions" workflow from the Actions tab.
MSG
