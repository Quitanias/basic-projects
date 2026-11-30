# 0001. LocalStack instead of a real AWS account

- Status: Accepted
- Date: 2026-11-28
- Deciders: Andreia Valente

## Context

Every AWS API call in this repository goes to LocalStack. `terraform/provider.tf` points the `s3`, `ec2`, `iam`, `sts` and `rds` endpoints at `http://localhost:4566` (lines 14–20), sets `s3_use_path_style = true` (line 12), and disables credential validation, the metadata API probe and the account-ID lookup (lines 8–10). The endpoints are hard-coded; nothing switches them to a real region.

`scripts/bootstrap.sh` starts the emulator as one Docker container named `localstack` with `SERVICES=s3,ec2,iam,sts` (lines 38–42), and Vault in dev mode (`vault server -dev`, line 9). State is local: there is no `backend` block anywhere in `terraform/`, and `*.tfstate` is ignored (`.gitignore:4`).

Against a real account the same configuration would create a `c6a.2xlarge` instance (`terraform/dev.tfvars:8`), a 40 GiB `gp3` volume (`terraform/dev.tfvars:9-10`) and a Multi-AZ RDS instance (`modules/main.tf:18`); the instance, the volume and the database are what cost money, and the `local-exec` provisioner (`terraform/main.tf:22-24`) would run Ansible on every apply, including every test run.

LocalStack Community Edition does not emulate RDS. The root module therefore instantiates the RDS module only in the `prod` workspace (`terraform/main.tf:45-47`): `count = lookup(var.env, terraform.workspace, "dev") == "prod" ? 1 : 0`. The lookup falls back to `dev`, so the default workspace gets count 0.

## Decision

Keep a single AWS resource graph and redirect it to LocalStack instead of provisioning a real account, and gate the RDS module on the `prod` workspace so the unemulated service never blocks the default flow.

Implementation is entirely configuration: provider endpoints and the three skip flags in `terraform/provider.tf`, the `lookup`-based `count` in `terraform/main.tf:47`, and the container start in `scripts/bootstrap.sh:38-42`.

## Consequences

### Positive

- No cloud account, payment method or long-lived AWS key: the only AWS credentials are mock strings seeded into Vault (`scripts/bootstrap.sh:29-31`).
- Apply/destroy cycles are unmetered, which is what makes the Terratest run affordable and repeatable.
- The HCL stays provider-valid; moving to real AWS means deleting the endpoint block and the skip flags, not rewriting resources.
- CI plans against the same emulator with `localstack/localstack:3` (`ci.yml:158-164`), so the pipeline and the workstation share one behaviour model.

### Negative

- Emulation is partial: the RDS module is unreachable in the default workspace, and the bootstrap LocalStack does not enable `rds` at all (`scripts/bootstrap.sh:41`), so even the `prod` workspace would need LocalStack Pro.
- The flags that make the emulator work (`skip_credentials_validation`, `skip_metadata_api_check`, `skip_requesting_account_id`) also hide region and authentication mistakes that real AWS would reject.
- Endpoints are hard-coded in `provider.tf`, so a real run is a code edit rather than a variable switch.
- Image tags are not pinned consistently: `localstack/localstack` untagged in `bootstrap.sh:42`, `localstack/localstack:3` in `ci.yml:160`.
- Vault dev mode uses in-memory storage and a root token (`bootstrap.sh:9`, `17-19`); secrets and token vanish on restart.
- Local state, no locking: two concurrent applies in the same directory race.

### Neutral

- The lab is single-operator and single-region; there is no promotion path to a second environment.

## Alternatives considered

- **A real AWS sandbox account.** Accurate service behaviour, but it adds billing, IAM setup and the risk of resources left running after a failed test; rejected for a portfolio lab.
- **moto in server mode.** Would replace the container, but it is a second, differently behaving emulator and the pipeline would still need one for CI; rejected to avoid maintaining two.
- **Static checks only (`validate`, Checkov).** No runtime at all, but it would remove the apply path, the provisioner and the EBS/S3 graph that the repository exists to demonstrate.

## References

- `terraform/provider.tf`
- `terraform/main.tf`
- `terraform/terraform.tf`
- `terraform/dev.tfvars`
- `modules/main.tf`
- `scripts/bootstrap.sh`
- `.github/workflows/ci.yml`
- `.gitignore`
