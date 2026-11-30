# 0002. Vault username as a data source, password as an ephemeral write-only value

- Status: Accepted
- Date: 2026-11-28
- Deciders: Andreia Valente

## Context

The root module reads two Vault secrets with different downstream consumers.

`data "vault_kv_secret_v2" "username"` (`terraform/vault.tf:48-51`) reads `secret/username`. Its `db_username` key is passed to the RDS module as `db_username` (`terraform/main.tf:50`). That module variable is `sensitive = true` only (`modules/variables.tf:31-35`) and is consumed by `aws_db_instance.username` (`modules/main.tf:10`), an ordinary resource argument.

The password never exists as a normal value. `ephemeral "random_password" "rds_password"` (`vault.tf:9-12`) generates it; `vault_kv_secret_v2.generated_password` stores it through the write-only `data_json_wo` argument (`vault.tf:24-28`) with `data_json_wo_version = 1` (`vault.tf:30`). An ephemeral read of the same path, `ephemeral "vault_kv_secret_v2" "vault_ref"` (`vault.tf:36-39`), returns it for RDS: `password_wo = tostring(ephemeral.vault_kv_secret_v2.vault_ref.data["password"])` (`main.tf:51`) and `password_wo_version = vault_kv_secret_v2.generated_password.data_json_wo_version` (`main.tf:52`).

Inside `modules`, `password_wo` is declared `sensitive = true` **and** `ephemeral = true` (`variables.tf:55-60`), and lands on `aws_db_instance.password_wo` / `password_wo_version` (`modules/main.tf:11-12`). The AWS provider credentials follow the same shape (`provider.tf:6-7`, from `ephemeral "vault_kv_secret_v2" "aws_credentials"` at `vault.tf:43-46`).

## Decision

Keep the username behind a `data` source, and keep the password ephemeral end to end so it is never persisted, using write-only arguments plus a version counter.

The split is forced by the language, not stylistic. Terraform allows an ephemeral value only in ephemeral contexts: arguments of ephemeral resources, provider and provisioner blocks, ephemeral input variables (`ephemeral = true` on the receiving variable), and write-only arguments of managed resources (Terraform 1.11+; this root requires `~> 1.14.0`, `terraform/versions.tf:2`). Assigning an ephemeral value to an ordinary module argument is an error. `db_username` is consumed as a normal string by `aws_db_instance.username`, which has no write-only counterpart, so its value cannot be ephemeral and must come from a persisted read. `password` is consumed only by `password_wo`, a write-only argument, which is exactly the supported path.

## Consequences

### Positive

- The generated password is absent from state, plan and any saved plan file; Vault holds the only copy at `secret/vault` (`vault.tf:18-31`).
- The module boundary states the intent twice: `sensitive` governs display, `ephemeral` governs persistence. An edit that routes `password_wo` into a normal argument fails at plan time instead of silently writing the secret to state.
- `password_wo_version` gives a rotation trigger: it is the only thing the provider can compare, because it never reads the write-only value back.

### Negative

- The username is still in state in cleartext. `sensitive = true` redacts CLI output; it does not remove the value from state or plan. That asymmetry is a language constraint, but it means `secret/username` must be treated as an identifier, not a credential.
- The password makes a round trip through Vault, so Vault must be reachable and `secret/vault` must exist when the plan evaluates the ephemeral read: `scripts/bootstrap.sh:26-27` pre-creates it and CI seeds it (`ci.yml:206`).
- `cas = 1` (`vault.tf:21`) assumes the path already holds version 1 at the first write; `data_json_wo_version` is also a literal `1` (`vault.tf:30`), so a rotation means editing both.
- The plumbing only evaluates when the module count is 1, i.e. the `prod` workspace (`main.tf:46-47`), so the default local flow never exercises it.
- Vault runs in dev mode with a root token (`bootstrap.sh:9`, `17-19`) and in-memory storage; the secret store does not survive a restart.

### Neutral

- `sensitive` and `ephemeral` look similar in configuration but give different guarantees: the first hides output, the second prevents persistence.
- The "Vault holds the only copy" property leans on provider behaviour as much as on Terraform's: in the Vault v5 provider, `vault_kv_secret_v2` sets its deprecated `data` attribute to an empty map on read and exposes only metadata, so the drift-detection read does not put the password back into state. The ephemeral `vault_kv_secret_v2` read is the supported way to read the value back.

## Alternatives considered

- **Pass the password as a plain `sensitive` variable.** Fewer moving parts, but the value is written to state and to the plan file — the exact leak this design removes.
- **Mint database users with Vault's database secrets engine.** No stored master password and real short-lived credentials, but the engine is not configured locally and RDS itself is LocalStack Pro-gated.
- **Mark `db_username` ephemeral too, for symmetry.** Not expressible in this shape: the consumer is an ordinary argument, and Terraform rejects ephemeral values outside ephemeral contexts.

## References

- `terraform/vault.tf`
- `terraform/main.tf`
- `terraform/provider.tf`
- `terraform/versions.tf`
- `modules/variables.tf`
- `modules/main.tf`
- `scripts/bootstrap.sh`
- `.github/workflows/ci.yml`
