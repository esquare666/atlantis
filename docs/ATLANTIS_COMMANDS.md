# Atlantis Setup and Management Commands

## Table of Contents

1. [Initial Setup](#initial-setup)
2. [Container Management](#container-management)
3. [Configuration Updates](#configuration-updates)
4. [GitHub Setup](#github-setup)
5. [Atlantis Usage](#atlantis-usage)
6. [Troubleshooting](#troubleshooting)

---

## Initial Setup

### Build Atlantis Container

```bash
cd /Users/nz3es/git/atlantis/server
podman build -t atlantis:latest .
```

### Run Atlantis Container

```bash
podman run -d \
  --name atlantis \
  -p 4141:4141 \
  -v /Users/nz3es/git/atlantis/server/data:/home/atlantis/data:Z \
  -e ATLANTIS_ATLANTIS_URL=https://www.3es.nz \
  -e ATLANTIS_GH_USER=esquare666 \
  -e ATLANTIS_GH_TOKEN=your_github_token \
  -e ATLANTIS_GH_WEBHOOK_SECRET=your_webhook_secret \
  -e ATLANTIS_REPO_ALLOWLIST=github.com/esquare666/* \
  -e ATLANTIS_DATA_DIR=/home/atlantis/data \
  -e GOOGLE_APPLICATION_CREDENTIALS=/home/atlantis/gcp-credentials.json \
  -e GCP_PROJECT=iac-01 \
  -e GCP_REGION=australia-southeast2 \
  atlantis:latest server \
  --repo-config=/home/atlantis/repos.yaml
```

**Note:** We do NOT use `-e ATLANTIS_ENABLE_POLICY_CHECKS=true` because policy enforcement is implemented via custom Conftest execution in the workflow.

---

## Container Management

### Start/Stop/Restart Container

```bash
# Start
podman start atlantis

# Stop
podman stop atlantis

# Restart
podman restart atlantis
```

### View Logs

```bash
# Real-time logs
podman logs -f atlantis

# Last 50 lines
podman logs --tail=50 atlantis

# Logs since specific time
podman logs --since=5m atlantis

# Save logs to file
podman logs atlantis > /Users/nz3es/git/atlantis/server/logs/$(date +%d%b-%H%M).log
```

### Execute Commands Inside Container

```bash
# Interactive shell
podman exec -it atlantis sh

# Check repos.yaml configuration
podman exec atlantis cat /home/atlantis/repos.yaml

# Check specific setting
podman exec atlantis grep "apply_requirements" /home/atlantis/repos.yaml

# List workspace directories
podman exec atlantis ls -la /home/atlantis/data/repos/esquare666/iac/

# Restore deleted module files (if needed)
podman exec atlantis sh -c "cd /home/atlantis/data/repos/esquare666/iac/7/nz3es_gcp_stg_data-plane_australia-southeast2_network && git restore modules/"
```

### Remove and Recreate Container

```bash
# Stop and remove container
podman stop atlantis
podman rm atlantis

# Rebuild and restart (use the run command from Initial Setup)
```

---

## Configuration Updates

### Update repos.yaml and Apply Changes

```bash
# Edit repos.yaml locally
vim /Users/nz3es/git/atlantis/server/repos.yaml

# Copy to container
podman cp /Users/nz3es/git/atlantis/server/repos.yaml atlantis:/home/atlantis/repos.yaml
podman cp /Users/nz3es/git/atlantis/server/repos_policy.yaml atlantis:/home/atlantis/repos.yaml

# Restart to apply changes
podman ps; podman restart atlantis;sleep 5;podman ps

# Verify changes
podman exec atlantis cat /home/atlantis/repos.yaml | grep -A5 "apply_requirements"
```

### Common Configuration Changes

#### Enable Approval Requirements

```yaml
# In repos.yaml line 10
apply_requirements: [approved, mergeable]
```

#### Disable Approval Requirements (Solo Testing)

```yaml
# In repos.yaml line 10
apply_requirements: [mergeable]
```

#### Update Cleanup Script

```yaml
# Plan workflow cleanup (around line 39-50)
- run:
    command: |
      WORKSPACE_DIR="/home/atlantis/data/repos/esquare666/$BASE_REPO_NAME/$PULL_NUM/$WORKSPACE"
      if [ -d "$WORKSPACE_DIR" ]; then
        echo "Removing TG cache from $WORKSPACE_DIR..."
        find "$WORKSPACE_DIR" -name '.terragrunt-cache' -type d -exec rm -rf {} + 2>/dev/null || true
        find "$WORKSPACE_DIR" -name '.terraform.lock.hcl' -type f -delete 2>/dev/null || true
        find "$WORKSPACE_DIR" -name '.terraform*' -exec rm -rf {} + 2>/dev/null || true
      else
        echo "Workspace directory $WORKSPACE_DIR does not exist yet, skipping cache cleanup"
      fi
    output: show
```

---

## GitHub Setup

### Enable Branch Protection with CODEOWNERS

```bash
gh api repos/esquare666/iac/branches/main/protection -X PUT --input - << 'EOF'
{
  "required_status_checks": {
    "strict": false,
    "contexts": []
  },
  "enforce_admins": false,
  "required_pull_request_reviews": {
    "required_approving_review_count": 1,
    "dismiss_stale_reviews": true,
    "require_code_owner_reviews": true
  },
  "restrictions": null,
  "required_linear_history": false,
  "allow_force_pushes": false,
  "allow_deletions": false
}
EOF
```

### Check Branch Protection Status

```bash
gh api repos/esquare666/iac/branches/main/protection | jq '.'
```

### View CODEOWNERS File

```bash
cat /Users/nz3es/git/atlantis/iac/.github/CODEOWNERS
```

### Add Collaborator

```bash
gh api repos/esquare666/iac/collaborators/USERNAME -X PUT
```

---

## Atlantis Usage

### PR Commands (Comment on GitHub PR)

#### Plan All Projects

```
atlantis plan
```

#### Plan Specific Directory/Workspace

```
atlantis plan -d nz3es/gcp/stg/data-plane/australia-southeast2/network -w nz3es_gcp_stg_data-plane_australia-southeast2_network
```

#### Apply All Projects

```
atlantis apply
```

#### Apply Specific Directory/Workspace

```
atlantis apply -d nz3es/gcp/stg/data-plane/australia-southeast2/network -w nz3es_gcp_stg_data-plane_australia-southeast2_network
```

#### Unlock All Projects

```
atlantis unlock
```

#### View Help

```
atlantis help
```

### GitHub CLI Commands for PRs

#### Create PR

```bash
cd /Users/nz3es/git/atlantis/iac
git checkout -b feature-branch
# Make changes
git add .
git commit -m "Your commit message"
git push origin feature-branch
gh pr create --title "Your PR Title" --body "Description"
```

#### View PR

```bash
gh pr view PR_NUMBER --repo esquare666/iac
gh pr view PR_NUMBER --repo esquare666/iac --comments
```

#### Comment on PR

```bash
gh pr comment PR_NUMBER --repo esquare666/iac --body "atlantis plan"
```

#### Approve PR (from second account)

```bash
gh pr review PR_NUMBER --repo esquare666/iac --approve --body "LGTM"
```

#### List PRs

```bash
gh pr list --repo esquare666/iac --state open
```

#### Close PR

```bash
gh pr close PR_NUMBER --repo esquare666/iac
```

---

## Troubleshooting

### Clear Stale Plans

```bash
# Delete cached atlantis.yaml and commit tracking
podman exec atlantis rm -rf /home/atlantis/data/repos/esquare666/iac/PR_NUM/*/atlantis.yaml
podman exec atlantis rm -rf /home/atlantis/data/repos/esquare666/iac/PR_NUM/*/commit.txt

# Then trigger fresh plan
gh pr comment PR_NUM --repo esquare666/iac --body "atlantis plan"
```

### Fix "Stale Plan" Error

When you see "Saved plan is stale":

1. Run `atlantis plan` again to regenerate plans
2. Then run `atlantis apply`

### Force Plan After Reverting Changes

When you revert changes, Atlantis may not detect any difference (your branch matches main).
To force a plan for a specific workspace:

```bash
# Force plan with directory and workspace
gh pr comment PR_NUM --repo esquare666/iac --body "atlantis plan -d nz3es/gcp/stg/data-plane/australia-southeast2/network -w nz3es_gcp_stg_data-plane_australia-southeast2_network"
```

**Why this happens:**

- Atlantis compares your PR branch against the base branch (main)
- After reverting, both branches have the same code
- Result: "0 projects to be planned" (even if infrastructure exists)
- Solution: Manually specify directory + workspace to force plan

### Restore Deleted Module Files

```bash
# List workspaces
podman exec atlantis ls /home/atlantis/data/repos/esquare666/iac/PR_NUM/

# Check Git status
podman exec atlantis sh -c "cd /home/atlantis/data/repos/esquare666/iac/PR_NUM/WORKSPACE_NAME && git status modules/"

# Restore modules
podman exec atlantis sh -c "cd /home/atlantis/data/repos/esquare666/iac/PR_NUM/WORKSPACE_NAME && git restore modules/"
```

### Delete GCS State Files (Use with Caution!)

```bash
# List state files
gsutil ls -r gs://nz3es-tf-state-iac/tfstate/nz3es/

# Delete specific state
gsutil rm gs://nz3es-tf-state-iac/tfstate/nz3es/gcp/stg/data-plane/australia-southeast2/network/default.tfstate

# Delete all state under a path (DANGEROUS!)
gsutil -m rm -r gs://nz3es-tf-state-iac/tfstate/nz3es/gcp/stg/
```

### Check Terraform State

```bash
# View state contents
gsutil cat gs://nz3es-tf-state-iac/tfstate/PATH/default.tfstate | jq '.resources'
```

### Debug Atlantis Issues

#### Check if Atlantis is running

```bash
podman ps | grep atlantis
```

#### Check port binding

```bash
podman port atlantis
```

#### Test webhook endpoint

```bash
curl -X POST https://www.3es.nz/events \
  -H "X-GitHub-Event: ping" \
  -H "X-Hub-Signature-256: test"
```

#### View environment variables

```bash
podman exec atlantis env | grep -E "ATLANTIS|GCP|GOOGLE"
```

### Check GitHub Webhook Deliveries

```bash
gh api repos/esquare666/iac/hooks | jq '.[] | {id, name, config}'
```

---

## Quick Reference

### File Locations

| File | Location |
|------|----------|
| Dockerfile | `/Users/nz3es/git/atlantis/server/Dockerfile` |
| repos.yaml | `/Users/nz3es/git/atlantis/server/repos.yaml` |
| CODEOWNERS | `/Users/nz3es/git/atlantis/iac/.github/CODEOWNERS` |
| Atlantis data | `/Users/nz3es/git/atlantis/server/data/` |
| Container repos.yaml | `/home/atlantis/repos.yaml` |
| Container data | `/home/atlantis/data/` |
| IaC root config | `/Users/nz3es/git/atlantis/iac/root.hcl` |
| Terraform modules | `/Users/nz3es/git/atlantis/iac/modules/` |

### Important URLs

- Atlantis: <https://www.3es.nz>
- GitHub Repo: <https://github.com/esquare666/iac>
- Branch Protection: <https://github.com/esquare666/iac/settings/branches>
- Webhooks: <https://github.com/esquare666/iac/settings/hooks>

### Environment Variables

#### Custom Environment Variables (Set via podman run -e)

```bash
ATLANTIS_ATLANTIS_URL=https://www.3es.nz
ATLANTIS_GH_USER=esquare666
ATLANTIS_GH_TOKEN=<your_token>
ATLANTIS_GH_WEBHOOK_SECRET=<your_secret>
ATLANTIS_REPO_ALLOWLIST=github.com/esquare666/*
ATLANTIS_DATA_DIR=/home/atlantis/data
GOOGLE_APPLICATION_CREDENTIALS=/home/atlantis/gcp-credentials.json
GCP_PROJECT=iac-01
GCP_REGION=australia-southeast2
```

**Note on Policy Checking:**
- We do NOT use `ATLANTIS_ENABLE_POLICY_CHECKS=true`
- Policy enforcement is implemented via custom Conftest execution in the plan workflow
- See repos_policy.yaml lines 145-151 for the policy check implementation
- This approach provides better integration with Terragrunt and more control over policy enforcement

#### Atlantis Built-in Variables (Available in Workflow Steps)

These variables are automatically available in `repos.yaml` workflow steps:

| Variable | Description | Example Value |
|----------|-------------|---------------|
| `$ATLANTIS_TERRAFORM_VERSION` | Terraform version for the project | `1.13.3` |
| `$PLANFILE` | Absolute path to the plan file | `/home/atlantis/data/repos/.../default.tfplan` |
| `$SHOWFILE` | Absolute path to the JSON plan file | `/home/atlantis/data/repos/.../default.json` |
| `$BASE_REPO_NAME` | Repository name without org | `iac` |
| `$BASE_REPO_OWNER` | Repository owner/organization | `esquare666` |
| `$HEAD_REPO_NAME` | Head repository name (for forks) | `iac` |
| `$HEAD_REPO_OWNER` | Head repository owner (for forks) | `esquare666` |
| `$HEAD_BRANCH_NAME` | PR source branch name | `feature-branch` |
| `$BASE_BRANCH_NAME` | PR target branch name | `main` |
| `$PULL_NUM` | Pull request number | `14` |
| `$PULL_AUTHOR` | PR author username | `esquare666` |
| `$DIR` | Relative path to the project directory | `nz3es/gcp/stg/data-plane/...` |
| `$WORKSPACE` | Terraform workspace name | `nz3es_gcp_stg_data-plane_...` |
| `$PROJECT_NAME` | Project name (dir + workspace) | `nz3es_gcp_stg_data-plane_...` |
| `$USER_NAME` | User who ran the command | `esquare666` |
| `$COMMENT_ARGS` | Additional arguments from comment | `-var foo=bar` |

**Usage Example in repos.yaml:**

```yaml
workflows:
  terragrunt:
    plan:
      steps:
        - run: |
            # Use built-in variables
            echo "Planning for workspace: $WORKSPACE"
            echo "Pull Request: #$PULL_NUM by $PULL_AUTHOR"
            WORKSPACE_DIR="$ATLANTIS_DATA_DIR/repos/$BASE_REPO_OWNER/$BASE_REPO_NAME/$PULL_NUM/$WORKSPACE"
            terraform${ATLANTIS_TERRAFORM_VERSION} show -json "$PLANFILE" > "$SHOWFILE"
```

**Note:** All path variables (`$PLANFILE`, `$SHOWFILE`) contain **absolute paths**, not relative paths.

---

## Notes

- **Module files issue**: The cleanup script previously deleted `*.tf` files including modules. This has been fixed by removing that line from the cleanup script.
- **Workspace naming**: Using `--create-workspace` flag gives path-based workspace names instead of `default`
- **Approval workflow**: Requires both Atlantis `apply_requirements: [approved, mergeable]` AND GitHub branch protection
- **State management**: Terraform state is stored in GCS bucket `nz3es-tf-state-iac`
- **Terragrunt versions**: Using `terraform1.13.3` and Terragrunt v0.72.2
- **Policy enforcement**: Uses custom Conftest execution in plan workflow (not Atlantis built-in policy checking)
  - Policy files: `/home/atlantis/policy/data-plane-dns-cert/validation.rego`
  - Blocks: .com domains for DNS zones, DNS records, and SSL certificates
  - Allows: *.sre.nz3es.example.com subdomains (SRE tooling only)
  - Implementation: repos_policy.yaml lines 145-151

---

Generated: $(date)
