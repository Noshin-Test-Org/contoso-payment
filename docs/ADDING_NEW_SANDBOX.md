# Adding a New Sandbox

This guide covers onboarding a new sandbox org with a `contoso-payment` repo that syncs with `xfabric-sec/terraform-rca-e2e` and deploys to GCP.

## Prerequisites

Before running the script, ensure the following are in place:

### Local tools
- `gh` CLI authenticated with required scopes:
  ```bash
  gh auth login
  gh auth refresh -s workflow,write:packages
  ```
- `gcloud` CLI authenticated with access to the new GCP project:
  ```bash
  gcloud auth login --update-adc
  ```
- `python3` available (used by the script to update workflow files)

### Access
- **Write** access on `xfabric-sec/terraform-rca-e2e` repo (to push a feature branch and open a PR)
- **Owner** role on the new sandbox org (to configure org settings)
- GCP access to the new project with sufficient permissions to create service accounts, buckets, and IAM bindings

### One-time setup (already done)
- `cielara-sync-bot` GitHub App created and installed on `xfabric-sec` org

---

## Automated Steps (script)

Run the script from the root of this repo:

```bash
./scripts/add-sandbox.sh \
  --org <github-org> \
  --gcp-project <gcp-project-id>
```

**Example:**
```bash
./scripts/add-sandbox.sh \
  --org cielara-sandbox4 \
  --gcp-project sandbox4evalsapplications
```

The script handles:

| Step | What it does                                                                                                  |
|------|---------------------------------------------------------------------------------------------------------------|
| 1/8  | Creates `contoso-payment` repo in the new org (private), initializes `main` branch                            |
| 2/8  | Creates GCS Terraform state bucket with versioning                                                            |
| 3/8  | Creates GCP service account, grants 14 required roles, saves key to `~/.config/cielara/<project>-sa-key.json` |
| 4/8  | Commits `backend.tf`, `ci.tfvars`, and `deploy.yml` to the new repo's `main` branch                           |
| 5/8  | Sets `GCP_PROJECT_ID`, `GCP_SA_KEY`, `DB_PASSWORD`, `GHCR_TOKEN` secrets in the new repo                      |
| 6/8  | Creates a feature branch in `xfabric-sec/terraform-rca-e2e`, adds the new org to sync workflow matrices       |
| 7/8  | Opens a PR in the source repo                                                                                 |
| 8/8  | Prints next steps                                                                                             |

All steps are idempotent — safe to re-run if interrupted.

---

## Manual Steps (required after script)

### 1. Install cielara-sync-bot on the new org

Go to: `https://github.com/apps/cielara-sync-bot/installations/new`

Select the new org and install. This allows the sync workflows in `xfabric-sec/terraform-rca-e2e` to push code and PRs to the sandbox repo.

### 2. Enable read/write workflow permissions on the new org

Go to: `https://github.com/organizations/<org>/settings/actions`

Under **Workflow permissions** → select **Read and write permissions** → Save.

This is required for `GITHUB_TOKEN` to push Docker images to GHCR.

> If this setting is greyed out, the org is under a GitHub Enterprise policy that locks it. Contact the enterprise admin to enable it.

### 3. Merge the PR in the source repo

Review and merge the PR opened by the script in `xfabric-sec/terraform-rca-e2e` (titled `feat: add <org> to sync workflows`). This PR adds the new sandbox to the sync workflow matrices. Merging triggers the `sync-code` workflow which copies all source files to the new sandbox repo and kicks off the deploy workflow there.

### 4. Make the GHCR package public (after first deploy)

After the first deploy succeeds, make the Docker image package public so GCP can pull it without authentication:

Go to: `https://github.com/orgs/<org>/packages/container/contoso-payment/settings`

Under **Danger Zone** → **Change visibility** → **Public** → confirm.

> The deploy workflow attempts this automatically via the GitHub API, but it may silently fail due to org-level package permission restrictions. Always verify manually after the first deploy.

---

## What happens after merge

1. `sync-code` workflow runs → copies all files from `xfabric-sec/terraform-rca-e2e` to `<org>/contoso-payment`
2. The push to `main` triggers `deploy.yml` in the sandbox repo
3. Deploy builds and pushes the Docker image to GHCR, runs Terraform, provisions all GCP infrastructure

---

## Secrets reference

| Secret           | Description                                                                    | Set by |
|------------------|--------------------------------------------------------------------------------|--------|
| `GCP_PROJECT_ID` | GCP project ID                                                                 | Script |
| `GCP_SA_KEY`     | Service account JSON key (full file contents)                                  | Script |
| `DB_PASSWORD`    | Database password (`<org>-contoso-payment`)                                    | Script |
| `GHCR_TOKEN`     | Authenticated `gh` CLI token with `write:packages` scope — used for GHCR login | Script |

---

## SA key management

The SA key is saved to `~/.config/cielara/<gcp-project>-sa-key.json` (outside the repo to prevent accidental commits). Once the deploy succeeds and `GCP_SA_KEY` is confirmed working, delete the local file:

```bash
rm ~/.config/cielara/<gcp-project>-sa-key.json
```

To revoke the key from GCP:

```bash
gcloud iam service-accounts keys list \
  --iam-account=contoso-payment-gh-actions@<project>.iam.gserviceaccount.com

gcloud iam service-accounts keys delete <KEY_ID> \
  --iam-account=contoso-payment-gh-actions@<project>.iam.gserviceaccount.com
```

---

## Troubleshooting

| Error                                                | Cause                                                                      | Fix                                                                                                                                                                                       |
|------------------------------------------------------|----------------------------------------------------------------------------|-------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------|
| `Not Found` on GitHub App token                      | cielara-sync-bot not installed on the new org                              | Complete manual step 1                                                                                                                                                                    |
| `permission_denied: write_package`                   | Org workflow permissions set to read-only                                  | Complete manual step 2                                                                                                                                                                    |
| `Invalid JWT Signature` on GCP auth                  | SA key was corrupted when setting the secret (newline stripping)           | Re-set correctly: `gh secret set GCP_SA_KEY --repo <target> < ~/.config/cielara/<project>-sa-key.json`                                                                                    |
| `iam.serviceAccountKeys.create` denied               | `contoso-payment-gh-actions` SA missing `roles/iam.serviceAccountKeyAdmin` | Grant it: `gcloud projects add-iam-policy-binding <project> --member=serviceAccount:contoso-payment-gh-actions@<project>.iam.gserviceaccount.com --role=roles/iam.serviceAccountKeyAdmin` |
| `Cannot modify allocated ranges in CreateConnection` | Service networking connection already exists from a previous partial run   | Handled automatically via `update_on_creation_fail = true` — re-run the deploy                                                                                                            |
| `Invalid for_each argument` in Terraform plan        | SA email derived from resource output (known only after apply)             | Fixed in source repo — ensure latest `main` is synced to the sandbox                                                                                                                      |
| `gh token is missing 'workflow' scope`               | Scopes not refreshed after `gh auth login`                                 | Run: `gh auth refresh -s workflow,write:packages`                                                                                                                                         |
