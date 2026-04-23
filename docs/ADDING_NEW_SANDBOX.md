# Adding a New Sandbox

This guide covers onboarding a new sandbox org with a `contoso-payment` repo that syncs from `cielara-sandbox-seed/contoso-payment` (via `xfabric-sec/terraform-rca-e2e` as source of truth) and deploys to GCP.

## Prerequisites

Before running the script, ensure the following are in place:

### Local tools
- `gh` CLI authenticated with required scopes:
  ```bash
  gh auth login
  gh auth refresh -h github.com -s workflow,admin:org
  ```
- `gcloud` CLI authenticated with access to the new GCP project:
  ```bash
  gcloud auth login --update-adc
  ```
- `python3` available (used by the script to update workflow files)
- **1Password CLI** — used to pull the GitHub App private key at runtime:
  ```bash
  brew install 1password-cli
  ```

### 1Password authentication

The script reads the `cielara-sync-bot` GitHub App private key from the **xFabric Security Inc** 1Password account (`xfabricsecurityinc.1password.com`). You must be signed in before running the script.

**First-time setup** — add the account to the CLI:
```bash
op account add --address xfabricsecurityinc.1password.com
```

When prompted, the CLI opens your browser to complete SSO authentication via the xFabric Security Inc identity provider. After approving, the account is saved locally.

**Sign in (each session):**
```bash
eval $(op signin --account xfabricsecurityinc)
```

This sets `OP_SESSION_xfabricsecurityinc` in your shell. The session lasts 30 minutes of inactivity; re-run it if you see `[ERROR] 401: Unauthorized` from the script's preflight check.

> If `op account add` fails with "account already exists", you can list configured accounts with `op account list` and sign in directly with the command above.

### Access
- **Write** access on `cielara-sandbox-seed/contoso-payment` (to push a feature branch adding the new org to sync matrices)
- **Owner** role on the new sandbox org (to configure org settings)
- GCP access to the new project with sufficient permissions to create service accounts, buckets, and IAM bindings
- Read access to vault `ictqjbhdfjsbijl7x3l3fhcx6m` in the xFabricsecurityinc 1Password account

### One-time setup (already done)
- `cielara-sync-bot` GitHub App created and installed on `xfabric-sec` and `cielara-sandbox-seed` orgs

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

| Step | What it does                                                                                                                    |
|------|---------------------------------------------------------------------------------------------------------------------------------|
| 1/8  | Creates `contoso-payment` repo in the new org (private), initializes `main` branch                                             |
| 2/8  | Creates GCS Terraform state bucket with versioning                                                                              |
| 3/8  | Creates GCP service account, grants 15 required roles, creates Artifact Registry repo, saves key to `~/.config/cielara/<project>-sa-key.json` |
| 4/8  | Commits `backend.tf`, `ci.tfvars`, and `deploy.yml` to the new repo's `main` branch                                            |
| 5/8  | Sets `GCP_PROJECT_ID`, `GCP_SA_KEY`, `DB_PASSWORD`, `APP_PRIVATE_KEY` secrets in the new repo                                  |
| 6/8  | Creates a feature branch in `cielara-sandbox-seed/contoso-payment`, adds the new org to sync-code and sync-pr matrices and dispatch options |
| 7/8  | Opens a PR in `cielara-sandbox-seed/contoso-payment`                                                                           |
| 8/8  | Prints next steps                                                                                                               |

All steps are idempotent — safe to re-run if interrupted.

---

## Manual Steps (required after script)

### 1. Install cielara-sync-bot on the new org

Go to: `https://github.com/apps/cielara-sync-bot/installations/new`

Select the new org and install. This allows the sync workflows in `cielara-sandbox-seed/contoso-payment` to push code and PRs to the new sandbox repo.

### 2. Enable read/write workflow permissions on the new org

Go to: `https://github.com/organizations/<org>/settings/actions`

Under **Workflow permissions** → select **Read and write permissions** → Save.

> If this setting is greyed out, the org is under a GitHub Enterprise policy that locks it. Contact the enterprise admin to enable it.

### 3. Merge the PR in the seed repo

Review and merge the PR opened by the script in `cielara-sandbox-seed/contoso-payment` (titled `feat: add <org> to sync workflows`). This PR adds the new sandbox to the seed sync-code and sync-pr matrices. Merging triggers the seed `sync-code` workflow which copies all content from seed to the new sandbox repo and kicks off the deploy workflow there.

---

## What happens after merge

1. Seed `sync-code.yml` fires → rsync from `cielara-sandbox-seed/contoso-payment` main → `<org>/contoso-payment` main
2. Push to sandbox `main` triggers `deploy.yml` in the sandbox repo
3. Deploy builds the Docker image, pushes to Artifact Registry (`us-central1-docker.pkg.dev/<project>/contoso-payment/app`), runs Terraform, provisions all GCP infrastructure

Future code changes flow: `xfabric-sec/terraform-rca-e2e` → (manual promote) → `cielara-sandbox-seed/contoso-payment` → (auto) → `<org>/contoso-payment`

Future PR sync: add `sandbox-sync` label to any xfabric-sec PR → auto-promotes to seed → auto-fans out to all sandboxes including the new one.

---

## Secrets reference

| Secret            | Description                                                       | Set by |
|-------------------|-------------------------------------------------------------------|--------|
| `GCP_PROJECT_ID`  | GCP project ID                                                    | Script |
| `GCP_SA_KEY`      | Service account JSON key (full file contents)                     | Script |
| `DB_PASSWORD`     | Database password (`<org>-contoso-payment`)                       | Script |
| `APP_PRIVATE_KEY` | `cielara-sync-bot` GitHub App private key (read from 1Password)  | Script |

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
| `[ERROR] 401: Unauthorized` from op preflight        | 1Password session expired or not signed in                                 | Run: `eval $(op signin --account xfabricsecurityinc)`                                                                                                                                    |
| `Cannot read APP_PRIVATE_KEY from 1Password`         | No read access to vault `ictqjbhdfjsbijl7x3l3fhcx6m`                      | Verify vault access: `op vault list \| grep ictqjbhdfjsbijl7x3l3fhcx6m`; request access from vault owner                                                                                |
| `Not Found` on GitHub App token                      | cielara-sync-bot not installed on the new org                              | Complete manual step 1                                                                                                                                                                    |
| `denied: Permission "artifactregistry.repositories.uploadArtifacts" denied` | SA missing Artifact Registry role | Re-run step 3: script grants `roles/artifactregistry.writer`                                                                                                                             |
| `Invalid JWT Signature` on GCP auth                  | SA key was corrupted when setting the secret (newline stripping)           | Re-set correctly: `gh secret set GCP_SA_KEY --repo <target> < ~/.config/cielara/<project>-sa-key.json`                                                                                    |
| `iam.serviceAccountKeys.create` denied               | `contoso-payment-gh-actions` SA missing `roles/iam.serviceAccountKeyAdmin` | Grant it: `gcloud projects add-iam-policy-binding <project> --member=serviceAccount:contoso-payment-gh-actions@<project>.iam.gserviceaccount.com --role=roles/iam.serviceAccountKeyAdmin` |
| `Cannot modify allocated ranges in CreateConnection` | Service networking connection already exists from a previous partial run   | Handled automatically via `update_on_creation_fail = true` — re-run the deploy                                                                                                            |
| `Invalid for_each argument` in Terraform plan        | SA email derived from resource output (known only after apply)             | Fixed in source repo — ensure latest `main` is synced to the sandbox                                                                                                                      |
| `gh token is missing 'workflow' scope`               | Scopes not refreshed after `gh auth login`                                 | Run: `gh auth refresh -h github.com -s workflow,admin:org`                                                                                                                               |
