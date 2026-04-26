#!/usr/bin/env bash
# =============================================================================
# add-sandbox.sh
# =============================================================================
# Automates onboarding a new sandbox org with a contoso-payment repo.
#
# Usage:
#   ./scripts/add-sandbox.sh \
#     --org cielara-sandbox5 \
#     --gcp-project sandbox5evalsapplications
#
# Prerequisites:
#   - gh auth login  (with scopes: gh auth refresh -h github.com -s workflow,admin:org)
#   - gcloud auth login --update-adc  (with project access to GCP_PROJECT)
#   - gcloud IAM permission to mutate gs://terraform-state-contoso-common-1759949203
#     (storage.buckets.setIamPolicy on that bucket — this is a cross-project dependency
#     owned by the contoso-common GCP project; request access before running this script)
#   - op signin --account xfabricsecurityinc  (1Password CLI authenticated)
#   - Read access to vault ictqjbhdfjsbijl7x3l3fhcx6m in 1Password
#   - Admin access on both xfabric-sec org and the new sandbox org
#   - cielara-sync-bot GitHub App installed on cielara-sandbox-seed and the new sandbox org
# =============================================================================

set -euo pipefail

# --- Colors -------------------------------------------------------------------

BOLD='\033[1m'
CYAN='\033[0;36m'
GREEN='\033[0;32m'
YELLOW='\033[0;33m'
RED='\033[0;31m'
DIM='\033[2m'
RESET='\033[0m'

step()  { echo -e "${BOLD}${CYAN}$*${RESET}"; }
ok()    { echo -e "  ${GREEN}✓${RESET} $*"; }
skip()  { echo -e "  ${YELLOW}→${RESET} ${DIM}$* (skipped)${RESET}"; }
info()  { echo -e "  ${DIM}$*${RESET}"; }
err()   { echo -e "${RED}${BOLD}ERROR:${RESET} $*" >&2; }

# --- Preflight checks ---------------------------------------------------------

if ! gh auth token | xargs -I{} gh api -H "Authorization: token {}" user --jq '.login' &>/dev/null; then
  err "gh CLI is not authenticated. Run: gh auth login"
  exit 1
fi

GH_SCOPES=$(gh auth status 2>&1 | grep "Token scopes" || true)
if ! echo "${GH_SCOPES}" | grep -q "workflow"; then
  err "gh token is missing 'workflow' scope. Run: gh auth refresh -h github.com -s workflow,admin:org"
  exit 1
fi
if ! echo "${GH_SCOPES}" | grep -q "admin:org"; then
  err "gh token is missing 'admin:org' scope. Run: gh auth refresh -h github.com -s workflow,admin:org"
  exit 1
fi

# --- Argument parsing ---------------------------------------------------------

ORG=""
GCP_PROJECT=""
# GitHub App private key — sourced from 1Password at runtime, no file needed.
OP_PRIVATE_KEY_REF="op://ictqjbhdfjsbijl7x3l3fhcx6m/gfyrhhee6vaj4rnq2ceeyv4yua/private key"

usage() {
  echo "Usage: $0 --org <github-org> --gcp-project <project-id>"
  exit 1
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --org)          ORG="$2";         shift 2 ;;
    --gcp-project)  GCP_PROJECT="$2"; shift 2 ;;
    *) usage ;;
  esac
done

[[ -z "$ORG" || -z "$GCP_PROJECT" ]] && usage

if ! op account list &>/dev/null; then
  err "1Password CLI not authenticated. Run: eval \$(op signin --account xfabricsecurityinc)"
  exit 1
fi

if ! op read "${OP_PRIVATE_KEY_REF}" >/dev/null 2>&1; then
  err "Cannot read APP_PRIVATE_KEY from 1Password (${OP_PRIVATE_KEY_REF})."
  err "Verify vault access: op vault list | grep ictqjbhdfjsbijl7x3l3fhcx6m"
  exit 1
fi

REPO_NAME="contoso-payment"
TARGET="${ORG}/${REPO_NAME}"
DB_PASSWORD="${ORG}-${REPO_NAME}"
BUCKET="contoso-payment-tfstate-${GCP_PROJECT}"
GCP_REGION="us-central1"
SEED_REPO="cielara-sandbox-seed/contoso-payment"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SOURCE_DIR="$(cd "${SCRIPT_DIR}/.." && pwd)"
SA_NAME="contoso-payment-gh-actions"
SA_EMAIL="${SA_NAME}@${GCP_PROJECT}.iam.gserviceaccount.com"
SA_KEY_DIR="${HOME}/.config/cielara"
SA_KEY_FILE="${SA_KEY_DIR}/${GCP_PROJECT}-sa-key.json"

echo ""
echo -e "${BOLD}${CYAN}══════════════════════════════════════════════${RESET}"
echo -e "${BOLD}  Adding new sandbox${RESET}"
echo -e "  ${DIM}Org:          ${RESET}${ORG}"
echo -e "  ${DIM}GCP Project:  ${RESET}${GCP_PROJECT}"
echo -e "  ${DIM}Target repo:  ${RESET}${TARGET}"
echo -e "  ${DIM}State bucket: ${RESET}gs://${BUCKET}"
echo -e "  ${DIM}SA email:     ${RESET}${SA_EMAIL}"
echo -e "  ${DIM}SA key:       ${RESET}${SA_KEY_FILE}"
echo -e "${BOLD}${CYAN}══════════════════════════════════════════════${RESET}"
echo ""

# --- Step 1: Create GitHub repo -----------------------------------------------

step "[1/8] Creating GitHub repo ${TARGET}..."
if gh repo view "${TARGET}" &>/dev/null; then
  skip "Repo already exists"
else
  gh repo create "${TARGET}" --private --description "Contoso Payment sandbox — ${ORG}"
  sleep 2
  # Initialize with empty commit so main branch exists
  TMPDIR=$(mktemp -d)
  git clone "https://x-access-token:$(gh auth token)@github.com/${TARGET}.git" "${TMPDIR}/repo"
  git -C "${TMPDIR}/repo" config user.email "github-actions[bot]@users.noreply.github.com"
  git -C "${TMPDIR}/repo" config user.name "github-actions[bot]"
  git -C "${TMPDIR}/repo" commit --allow-empty --no-gpg-sign -m "chore: initialize repo"
  git -C "${TMPDIR}/repo" push origin main
  ok "Repo created and initialized"
  rm -rf "${TMPDIR}"
fi

# --- Step 2: Create GCS state bucket ------------------------------------------

step "[2/8] Creating GCS state bucket gs://${BUCKET}..."
if gcloud storage buckets describe "gs://${BUCKET}" --project="${GCP_PROJECT}" &>/dev/null 2>&1; then
  skip "Bucket already exists"
else
  gcloud storage buckets create "gs://${BUCKET}" \
    --project="${GCP_PROJECT}" \
    --location="${GCP_REGION}" \
    --uniform-bucket-level-access
  gcloud storage buckets update "gs://${BUCKET}" --versioning
  ok "Bucket created with versioning"
fi

# --- Step 3: Create service account and key -----------------------------------

step "[3/8] Creating service account ${SA_EMAIL}..."

if gcloud iam service-accounts describe "${SA_EMAIL}" --project="${GCP_PROJECT}" &>/dev/null 2>&1; then
  skip "Service account already exists"
else
  gcloud iam service-accounts create "${SA_NAME}" \
    --display-name="Contoso Payment GitHub Actions" \
    --project="${GCP_PROJECT}"
  ok "Service account created"
fi

info "Granting required roles..."
for role in \
  roles/artifactregistry.writer \
  roles/cloudsql.admin \
  roles/compute.admin \
  roles/container.admin \
  roles/iam.serviceAccountAdmin \
  roles/iam.serviceAccountKeyAdmin \
  roles/iam.serviceAccountUser \
  roles/resourcemanager.projectIamAdmin \
  roles/servicenetworking.networksAdmin \
  roles/serviceusage.serviceUsageAdmin \
  roles/storage.admin \
  roles/spanner.admin \
  roles/bigtable.admin \
  roles/pubsub.admin \
  roles/cloudkms.admin; do
  gcloud projects add-iam-policy-binding "${GCP_PROJECT}" \
    --member="serviceAccount:${SA_EMAIL}" \
    --role="${role}" \
    --quiet >/dev/null
done

ok "Roles granted"

info "Granting read access to contoso-common remote state bucket..."
gcloud storage buckets add-iam-policy-binding gs://terraform-state-contoso-common-1759949203 \
  --member="serviceAccount:${SA_EMAIL}" \
  --role="roles/storage.objectViewer" \
  --quiet >/dev/null
ok "Remote state bucket access granted"

info "Creating Artifact Registry repository..."
if gcloud artifacts repositories describe contoso-payment \
  --location="${GCP_REGION}" --project="${GCP_PROJECT}" &>/dev/null 2>&1; then
  skip "AR repository already exists"
else
  gcloud artifacts repositories create contoso-payment \
    --repository-format=docker \
    --location="${GCP_REGION}" \
    --project="${GCP_PROJECT}" --quiet
  ok "AR repository created"
fi

mkdir -p "${SA_KEY_DIR}"
if [[ -f "${SA_KEY_FILE}" ]]; then
  skip "SA key file already exists at ${SA_KEY_FILE}"
else
  info "Generating key → ${SA_KEY_FILE}"
  gcloud iam service-accounts keys create "${SA_KEY_FILE}" \
    --iam-account="${SA_EMAIL}" \
    --project="${GCP_PROJECT}"
  ok "SA key saved"
fi

# --- Step 4: Add backend.tf ---------------------------------------------------

step "[4/8] Creating backend.tf, ci.tfvars, and deploy.yml in ${TARGET}..."
TMPDIR=$(mktemp -d)
git clone "https://x-access-token:$(gh auth token)@github.com/${TARGET}.git" "${TMPDIR}/repo"

mkdir -p "${TMPDIR}/repo/terraform/environments/staging"

cat > "${TMPDIR}/repo/terraform/environments/staging/backend.tf" <<EOF
# Remote State Backend Configuration
# GCS backend for storing Terraform state

terraform {
  backend "gcs" {
    bucket = "${BUCKET}"
    prefix = "contoso-payment/staging"
  }
}
EOF

# --- Step 4: Add ci.tfvars ----------------------------------------------------

info "Adding ci.tfvars..."

cat > "${TMPDIR}/repo/terraform/environments/staging/ci.tfvars" <<EOF
# Non-sensitive defaults for CI deployments.
# Sensitive values (project_id, app_image, database_password, private_network_id)
# are injected as -var flags in the workflow.

project_id          = "${GCP_PROJECT}"
environment         = "staging"
app_name            = "contoso-payment"
region              = "us-central1"
zone                = "us-central1-a"
team                = "cielara-ai"
cost_center         = "engineering"
app_image           = "us-central1-docker.pkg.dev/${GCP_PROJECT}/contoso-payment/app:latest"
database_password   = "${ORG}-${REPO_NAME}"
private_network_id  = "projects/${GCP_PROJECT}/global/networks/default"

# Feature flags
enable_k8s        = true
enable_storage    = true
enable_pubsub     = true
enable_bigtable   = true
enable_monitoring = false

# Minimal GKE: 1 node, autoscale up to 2
gke_config = {
  node_count     = 1
  min_node_count = 1
  max_node_count = 2
  machine_type   = "e2-standard-2"
  disk_size_gb   = 20
  preemptible    = true
  auto_upgrade   = true
  auto_repair    = true
}

db_config = {
  tier                = "db-f1-micro"
  database_version    = "POSTGRES_14"
  backup_enabled      = false
  availability_type   = "ZONAL"
  deletion_protection = false
  authorized_networks = []
}

storage_config = {
  storage_class               = "STANDARD"
  versioning_enabled          = false
  lifecycle_age_days          = 30
  public_access_prevention    = "enforced"
  uniform_bucket_level_access = true
}

bigtable_table_name          = "payments"
bigtable_num_nodes           = 1
bigtable_storage_type        = "SSD"
bigtable_column_families     = ["cf1"]
bigtable_deletion_protection = false
EOF

# --- Step 5: Add deploy.yml ---------------------------------------------------

info "Adding deploy.yml..."
mkdir -p "${TMPDIR}/repo/.github/workflows"

cat > "${TMPDIR}/repo/.github/workflows/deploy.yml" <<'WORKFLOW'
name: Deploy to GCP

on:
  push:
    branches: [main]
    paths:
      - 'app/**'
      - 'terraform/**'
      - '.github/workflows/deploy.yml'
  workflow_dispatch:

env:
  GCP_REGION: us-central1
  GCP_ZONE: us-central1-a
  CLUSTER_NAME: contoso-payment-staging-cluster
  TF_WORKING_DIR: terraform/environments/staging
  TF_STATE_PREFIX: contoso-payment/staging

jobs:
  build_push:
    name: Build and Push Image
    runs-on: ubuntu-latest
    permissions:
      contents: read
    outputs:
      image_tag: ${{ steps.image.outputs.tag }}

    steps:
      - uses: actions/checkout@v4

      - name: Authenticate to GCP
        uses: google-github-actions/auth@v2
        with:
          credentials_json: ${{ secrets.GCP_SA_KEY }}

      - name: Set up Cloud SDK
        uses: google-github-actions/setup-gcloud@v2
        with:
          project_id: ${{ secrets.GCP_PROJECT_ID }}

      - name: Configure Docker for Artifact Registry
        run: gcloud auth configure-docker ${{ env.GCP_REGION }}-docker.pkg.dev --quiet

      - name: Derive image tag
        id: image
        run: |
          TAG="sha-${GITHUB_SHA:0:7}"
          REGISTRY="${{ env.GCP_REGION }}-docker.pkg.dev/${{ secrets.GCP_PROJECT_ID }}/contoso-payment"
          echo "tag=${TAG}" >> "$GITHUB_OUTPUT"
          echo "ref=${REGISTRY}/app:${TAG}" >> "$GITHUB_OUTPUT"
          echo "latest=${REGISTRY}/app:latest" >> "$GITHUB_OUTPUT"

      - name: Set up Docker Buildx
        uses: docker/setup-buildx-action@v3

      - name: Build and push
        uses: docker/build-push-action@v6
        with:
          context: ./app
          push: true
          tags: |
            ${{ steps.image.outputs.ref }}
            ${{ steps.image.outputs.latest }}
          cache-from: type=gha
          cache-to: type=gha,mode=max

  deploy_infra:
    name: Deploy Infrastructure and App
    runs-on: ubuntu-latest
    needs: build_push

    defaults:
      run:
        working-directory: ${{ env.TF_WORKING_DIR }}

    steps:
      - uses: actions/checkout@v4

      - name: Authenticate to GCP
        uses: google-github-actions/auth@v2
        with:
          credentials_json: ${{ secrets.GCP_SA_KEY }}

      - name: Set up Cloud SDK
        uses: google-github-actions/setup-gcloud@v2
        with:
          project_id: ${{ secrets.GCP_PROJECT_ID }}
          install_components: gke-gcloud-auth-plugin

      - name: Enable required GCP APIs
        working-directory: .
        run: |
          for api in \
            artifactregistry.googleapis.com \
            compute.googleapis.com \
            container.googleapis.com \
            iam.googleapis.com \
            cloudresourcemanager.googleapis.com \
            spanner.googleapis.com \
            bigtableadmin.googleapis.com \
            pubsub.googleapis.com \
            storage.googleapis.com \
            sqladmin.googleapis.com \
            servicenetworking.googleapis.com \
            cloudkms.googleapis.com; do
            gcloud services enable "$api" --project=${{ secrets.GCP_PROJECT_ID }}
          done

      - name: Bootstrap State Bucket
        working-directory: .
        run: |
          BUCKET="gs://contoso-payment-tfstate-${{ secrets.GCP_PROJECT_ID }}"
          if gcloud storage buckets describe "$BUCKET" --project=${{ secrets.GCP_PROJECT_ID }} &>/dev/null; then
            echo "Bucket already exists, skipping"
          else
            gcloud storage buckets create "$BUCKET" \
              --project=${{ secrets.GCP_PROJECT_ID }} \
              --location=${{ env.GCP_REGION }} \
              --uniform-bucket-level-access
            gcloud storage buckets update "$BUCKET" --versioning
          fi

      - name: Generate GitHub App token for seed modules
        id: app-token
        uses: actions/create-github-app-token@v1
        with:
          app-id: 3227433
          private-key: ${{ secrets.APP_PRIVATE_KEY }}
          owner: cielara-sandbox-seed
          repositories: contoso-common

      - name: Configure git credentials for Terraform modules
        run: |
          git config --global url."https://x-access-token:${{ steps.app-token.outputs.token }}@github.com/cielara-sandbox-seed/".insteadOf "https://github.com/cielara-sandbox-seed/"

      - name: Setup Terraform
        uses: hashicorp/setup-terraform@v3
        with:
          terraform_version: 1.14.9
          terraform_wrapper: false

      - name: Terraform Init
        run: |
          terraform init \
            -backend-config="bucket=contoso-payment-tfstate-${{ secrets.GCP_PROJECT_ID }}" \
            -backend-config="prefix=${{ env.TF_STATE_PREFIX }}"

      - name: Terraform Validate
        run: terraform validate

      - name: Terraform Plan
        run: |
          IMAGE="${{ env.GCP_REGION }}-docker.pkg.dev/${{ secrets.GCP_PROJECT_ID }}/contoso-payment/app:${{ needs.build_push.outputs.image_tag }}"
          terraform plan \
            -var-file="ci.tfvars" \
            -var="project_id=${{ secrets.GCP_PROJECT_ID }}" \
            -var="app_image=${IMAGE}" \
            -var="database_password=${{ secrets.DB_PASSWORD }}" \
            -var="private_network_id=projects/${{ secrets.GCP_PROJECT_ID }}/global/networks/default" \
            ${{ secrets.PAGERDUTY_KEY != '' && format('-var="pagerduty_integration_key={0}"', secrets.PAGERDUTY_KEY) || '' }} \
            -out=tfplan

      - name: Terraform Apply
        run: terraform apply -auto-approve tfplan

  summary:
    name: Deployment Summary
    runs-on: ubuntu-latest
    needs: [build_push, deploy_infra]
    if: always()

    steps:
      - name: Print summary
        run: |
          if [ "${{ needs.deploy_infra.result }}" == "success" ]; then
            echo "Deployment complete"
            echo "Image:   ${{ env.GCP_REGION }}-docker.pkg.dev/***/contoso-payment/app:${{ needs.build_push.outputs.image_tag }}"
            echo "Cluster: ${{ env.CLUSTER_NAME }} (${{ env.GCP_ZONE }})"
          else
            echo "Deployment failed — check job logs above"
            exit 1
          fi
WORKFLOW

info "Validating generated deploy.yml..."
DEPLOY_YML="${TMPDIR}/repo/.github/workflows/deploy.yml"
for needle in \
  "Configure Docker for Artifact Registry" \
  "Derive image tag" \
  "Generate GitHub App token for seed modules" \
  "owner: cielara-sandbox-seed" \
  "repositories: contoso-common" \
  "github.com/cielara-sandbox-seed/\".insteadOf \"https://github.com/cielara-sandbox-seed/" \
  "Configure git credentials for Terraform modules" \
  "install_components: gke-gcloud-auth-plugin"; do
  if ! grep -qF "${needle}" "${DEPLOY_YML}"; then
    err "Generated deploy.yml missing required auth config: ${needle}"
    exit 1
  fi
done
ok "deploy.yml validation passed"

# Commit and push sandbox-specific files
git -C "${TMPDIR}/repo" config user.email "github-actions[bot]@users.noreply.github.com"
git -C "${TMPDIR}/repo" config user.name "github-actions[bot]"
git -C "${TMPDIR}/repo" add -A
if git -C "${TMPDIR}/repo" diff --cached --quiet; then
  skip "No changes to commit"
else
  git -C "${TMPDIR}/repo" commit --no-gpg-sign -m "chore: add backend.tf, ci.tfvars and deploy.yml for ${GCP_PROJECT}"
  git -C "${TMPDIR}/repo" push origin main
  ok "Files committed and pushed"
fi
rm -rf "${TMPDIR}"

# --- Step 6: Set GitHub secrets -----------------------------------------------

step "[5/8] Setting GitHub secrets in ${TARGET}..."
gh secret set GCP_PROJECT_ID  --body "${GCP_PROJECT}" --repo "${TARGET}"
gh secret set GCP_SA_KEY      --repo "${TARGET}" < "${SA_KEY_FILE}"
gh secret set DB_PASSWORD     --body "${DB_PASSWORD}" --repo "${TARGET}"
op read "${OP_PRIVATE_KEY_REF}" | gh secret set APP_PRIVATE_KEY --repo "${TARGET}"
ok "Secrets set: GCP_PROJECT_ID, GCP_SA_KEY, DB_PASSWORD, APP_PRIVATE_KEY"

# --- Step 7: Add to sync workflows in seed repo ----------------------------

step "[6/8] Adding ${TARGET} to sync workflows in ${SEED_REPO}..."

BRANCH="feat/add-sandbox-${ORG}"
SEED_TMPDIR=$(mktemp -d)
trap 'rm -rf "${SEED_TMPDIR}"' EXIT
git clone "https://x-access-token:$(gh auth token)@github.com/${SEED_REPO}.git" "${SEED_TMPDIR}/seed-repo"
git -C "${SEED_TMPDIR}/seed-repo" config user.email "github-actions[bot]@users.noreply.github.com"
git -C "${SEED_TMPDIR}/seed-repo" config user.name "github-actions[bot]"
git -C "${SEED_TMPDIR}/seed-repo" checkout -B "${BRANCH}"

for workflow in sync-code.yml sync-pr.yml; do
  FILE="${SEED_TMPDIR}/seed-repo/.github/workflows/${workflow}"
  python3 - "${FILE}" "${ORG}" "${TARGET}" <<'PYEOF'
import sys, re

file_path, org, target = sys.argv[1], sys.argv[2], sys.argv[3]

with open(file_path, 'r') as f:
    content = f.read()

# Add to matrix include block
new_entry = f"          - target: {target}\n            target_org: {org}\n"
if target not in content:
    content = content.replace("    steps:", f"{new_entry}\n    steps:", 1)
    print(f"  {file_path}: added {target} to matrix")
else:
    print(f"  {file_path}: {target} already in matrix, skipping")

# sync-pr.yml also has a workflow_dispatch options list — keep it in sync
if file_path.endswith("sync-pr.yml"):
    options_pattern = r'(        options:\n(?:          - \S+\n)+)'
    def add_option(m):
        block = m.group(1)
        if f"- {org}\n" in block:
            return block
        return block + f"          - {org}\n"
    new_content = re.sub(options_pattern, add_option, content)
    if new_content != content:
        content = new_content
        print(f"  {file_path}: added {org} to dispatch options")

with open(file_path, 'w') as f:
    f.write(content)
PYEOF
done

git -C "${SEED_TMPDIR}/seed-repo" add .github/workflows/sync-code.yml .github/workflows/sync-pr.yml
if git -C "${SEED_TMPDIR}/seed-repo" diff --cached --quiet; then
  skip "Sync workflows already up to date"
else
  git -C "${SEED_TMPDIR}/seed-repo" commit --no-gpg-sign -m "feat: add ${ORG} to sync workflows"
  git -C "${SEED_TMPDIR}/seed-repo" push -u origin "${BRANCH}"
  ok "Workflows updated and pushed to seed"

  step "[7/8] Opening PR in ${SEED_REPO}..."
  gh pr create \
    --repo "${SEED_REPO}" \
    --title "feat: add ${ORG} to sync workflows" \
    --body "Adds \`${TARGET}\` to seed sync-code and sync-pr matrix. Merging this will trigger the initial code sync to ${ORG}." \
    --head "${BRANCH}" \
    --base main
  ok "PR created in seed repo"
fi
rm -rf "${SEED_TMPDIR}"

# --- Step 8: Done -------------------------------------------------------------

echo ""
echo -e "${BOLD}${GREEN}══════════════════════════════════════════════${RESET}"
echo -e "${BOLD}${GREEN}  [8/8] All done! ${TARGET} is ready.${RESET}"
echo -e "${BOLD}${GREEN}══════════════════════════════════════════════${RESET}"
echo ""
echo -e "  ${YELLOW}SA key:${RESET} ${SA_KEY_FILE}"
echo -e "  ${DIM}Delete it once the GCP_SA_KEY secret is confirmed set.${RESET}"
echo ""
echo -e "${BOLD}  Next steps (manual):${RESET}"
echo -e "  ${CYAN}1.${RESET} Install cielara-sync-bot on ${ORG}:"
echo -e "     ${DIM}https://github.com/apps/cielara-sync-bot/installations/new${RESET}"
echo ""
echo -e "  ${CYAN}2.${RESET} Enable read/write workflow permissions on ${ORG}:"
echo -e "     ${DIM}https://github.com/organizations/${ORG}/settings/actions${RESET}"
echo -e "     ${DIM}→ Workflow permissions → Read and write permissions${RESET}"
echo ""
echo -e "  ${CYAN}3.${RESET} Review and merge the PR in ${SEED_REPO}"
echo -e "     ${DIM}(triggers initial code sync from seed → deploy to ${GCP_PROJECT})${RESET}"
echo ""
echo -e "  ${CYAN}4.${RESET} After first deploy succeeds, the app image is in Artifact Registry:"
echo -e "     ${DIM}us-central1-docker.pkg.dev/${GCP_PROJECT}/contoso-payment/app${RESET}"
echo -e "${BOLD}${GREEN}══════════════════════════════════════════════${RESET}"
