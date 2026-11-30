# 0005. CI as a security gate

- Status: Accepted
- Date: 2026-11-28
- Deciders: Andreia Valente

## Context

`.github/workflows/ci.yml` runs on every push and pull request. It has six jobs:

- `terraform` — `terraform fmt -check -recursive -diff`, `terraform init -backend=false`, `terraform validate`, then TFLint (`ci.yml:42-64`), all with `working-directory: terraform`.
- `security` — `pip install checkov` and `checkov -d terraform/ --compact --quiet` (`ci.yml:79-85`), reading `.checkov.yaml`.
- `terraform-docs` — injects a generated table into `terraform/README.md` (`ci.yml:88-101`).
- `ansible` — `ansible-playbook playbooks/deploy_app.yml --syntax-check` and `ansible-lint` (`ci.yml:126-132`).
- `container-security` — Trivy filesystem scan, `severity: CRITICAL,HIGH`, `exit-code: 1`, `ignore-unfixed: true`, `skip-dirs: ansible/collections` (`ci.yml:142-151`).
- `integration-test` — `needs: [terraform, ansible]`, LocalStack and Vault service containers, Vault CLI installed via apt, secrets seeded, then `terraform plan -var-file="dev.tfvars" -out=tfplan` (`ci.yml:154-212`).

The workflow declares `permissions: contents: read` (lines 8–10), cancels superseded runs on the same ref (`concurrency` group `${{ github.workflow }}-${{ github.ref }}`, lines 12–15), and sets `TF_IN_AUTOMATION`/`TF_INPUT` (lines 17–19). Versions are pinned in places: Terraform `1.14.6` in both Terraform jobs (lines 40, 183), TFLint `v0.53.0` (line 56), `aquasecurity/trivy-action@v0.36.0` (line 144), `terraform-docs/gh-actions@v1.4.1` (line 96). Others float: `pip install checkov` (line 80), `pip install ansible ansible-lint` (line 124), `localstack/localstack:3` (line 160), `hashicorp/vault:1.18` (line 166), and the Vault CLI from apt (lines 190–193). Actions are referenced by major tag, not commit SHA.

`.checkov.yaml` disables ten checks, each with a written reason: KMS-related checks the emulator cannot satisfy (`CKV_AWS_189`, `CKV_AWS_145`, `CKV_AWS_354`), S3 checks for a bucket with no data or consumer (`CKV_AWS_18`, `CKV_AWS_144`, `CKV2_AWS_61`, `CKV2_AWS_62`), an EC2 instance profile (`CKV2_AWS_41`), RDS enhanced monitoring (`CKV_AWS_118`) and RDS deletion protection (`CKV_AWS_293`).

## Decision

Make every push and pull request pass a read-only gate of formatting, validation, linting, policy scanning, vulnerability scanning and an emulated Terraform plan, with no cloud credentials and no write-capable token — the pipeline form of the no-cloud-account constraint in [ADR 0001](0001-localstack-instead-of-real-aws.md).

No CI step applies: the plan job runs in the default workspace where the RDS module count is 0 (`terraform/main.tf:47`), and the apply paths stay on the workstation — `make apply` (`Makefile:31-33`) and the Terratest harness. `permissions: contents: read` is the whole privilege set; the workflow needs nothing more because nothing pushes, comments or publishes.

## Consequences

### Positive

- Nothing in the workflow consumes a stored AWS credential or a user-defined secret: TFLint uses the auto-provided `secrets.GITHUB_TOKEN` (`ci.yml:61`) and the plan authenticates to a throwaway Vault container with `VAULT_TOKEN: root` (`ci.yml:212`).
- Failures are attributable to a small job, and Checkov's exclusions live in one reviewable file instead of inline `#checkov:skip` comments.
- `concurrency` cancels superseded runs, so a push storm does not queue stale jobs.
- The plan step proves the configuration can be evaluated end to end, including the Vault reads seeded at `ci.yml:204-206`.

### Negative

- Runtime: six jobs, two Terraform installs, a pip install, a Vault CLI install from apt, and an integration job that waits for `terraform` and `ansible`. A one-line README change pays the full cost.
- Pin maintenance is manual and split. `terraform_version: "1.14.6"` must keep satisfying `required_version = "~> 1.14.0"` (`terraform/versions.tf:2`), which is why the pin is repeated with a comment in two jobs. The floating installs can break the gate without any repository change.
- The ten skipped checks need review whenever the lab changes; a new resource can silently fall under an existing skip.
- The gate is not the local suite: no job runs Terratest or Molecule, so a green run says nothing about apply-time behaviour or idempotency.
- Coverage is narrower than it looks. `fmt` and TFLint run with `working-directory: terraform`, and `--recursive` does not reach the sibling `modules/` directory, so `modules/main.tf` — which is not `terraform fmt`-clean today — is never formatted or linted by CI. Checkov is invoked with `-d terraform/` while the RDS resources live in the sibling `modules/`, so whether those resources are scanned depends on Checkov resolving the local module source. The plan runs in the default workspace, so RDS is never planned. `terraform-docs` injects a README but nothing diffs it, so documentation drift is not enforced.
- Actions are pinned by tag, which is mutable; the workflow does not pin by commit SHA.

### Neutral

- `integration-test` needing `terraform` and `ansible` skips the plan when either fails, which saves runner time but hides plan feedback until both pass.

## Alternatives considered

- **One monolithic job.** Fewer moving parts, but one red status carries no signal about which check failed, and a format error stops the scanners behind it from running at all.
- **Run the full local suite in CI (Terratest and Molecule).** Highest fidelity, but it adds a Go toolchain and a privileged container run to every push, plus the apply/destroy time; the harness stays local and manual.
- **Pin every action by commit SHA.** Stronger supply-chain guarantee than mutable tags, at the cost of a bump chore with no automation in this repository; not adopted yet.
- **A managed plan service (Atlantis, Terraform Cloud).** Would add policy on the plan itself, but it needs an external account, credentials and a webhook — more moving parts than this lab wants.

## References

- `.github/workflows/ci.yml`
- `.checkov.yaml`
- `.tflint.hcl`
- `terraform/versions.tf`
- `terraform/main.tf`
- `modules/main.tf`
- `Makefile`
- `docs/adr/0001-localstack-instead-of-real-aws.md`
