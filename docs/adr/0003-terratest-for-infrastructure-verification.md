# 0003. Terratest for infrastructure verification

- Status: Accepted
- Date: 2026-11-28
- Deciders: Andreia Valente

## Context

`test/terraform_test.go` is the only test that applies the root module. It builds `terraform.Options` with `TerraformDir: "../terraform"`, `VarFiles: ["dev.tfvars"]` and `VAULT_ADDR`/`VAULT_TOKEN` taken from the process environment (lines 13–25), wraps them in `WithDefaultRetryableErrors` (line 13), defers `terraform.Destroy` before doing anything else (line 29), runs `terraform.InitAndApply` (line 33), reads the `instance_private_ip` and `ebs_volume_id` outputs (lines 36–37) and asserts both are non-empty (lines 40, 43).

The test imports no AWS SDK. The assertions are Terraform outputs declared in `terraform/outputs.tf:3-11`, so a pass means apply completed and the instance reported a private IP while the data volume reported an ID. `aws_volume_attachment.ebs_att` (`terraform/main.tf:29-33`) is created by the same run, but attachment state is not read back or asserted on its own.

`make test-tf` (`Makefile:44-47`) derives the Vault token from `vault.log` and runs `go test -v -timeout 30m`. Dependencies are pinned in `test/go.mod` (terratest v0.46.16, testify v1.8.4), except that `.gitignore:13-14` ignores `go.mod` and `go.sum`, so the pin lives only in the working copy; `scripts/bootstrap.sh:58-59` regenerates the files with `go mod tidy`. No CI job invokes the test.

## Decision

Verify the infrastructure by driving the real Terraform CLI from Go — init, apply, assert outputs, destroy — against the local LocalStack and Vault, with destroy deferred so a failing assertion still tears the stack down.

Environment plumbing and retry behaviour come from Terratest itself: `EnvVars` for the Vault token, `WithDefaultRetryableErrors` for the transient errors a local emulator produces, and `terraform.Output` to read the two outputs without parsing plan text.

## Consequences

### Positive

- It exercises the apply path that no plan can reach: the `local-exec` provisioner shelling into `../ansible` (`terraform/main.tf:22-24`), the EBS volume and its attachment, and the S3 bucket configuration in `terraform/terraform.tf`.
- Output assertions catch the "apply succeeded but the output is empty" failure class, which validation and plan both miss.
- No mocks: the AWS and Vault providers talk to live endpoints, so provider-side request handling is part of the test.
- Deferred destroy keeps runs repeatable and leaves the emulator clean when assertions fail.

### Negative

- Slow: a full apply, an Ansible run and a destroy, with a 30-minute cap (`Makefile:47`); it needs Docker for LocalStack, a running Vault with the secrets seeded by the Vault CLI, Go, and Ansible for the provisioner before the first assertion.
- `defer` only fires on a normal return. A panic, `SIGKILL` or a stuck provisioner leaves state and resources behind, and the token is scraped from `vault.log` rather than passed explicitly.
- The assertions are thinner than the name suggests: two non-empty strings. Instance type, encryption flags, attachment state and bucket policy are not checked, so a partially applied stack can pass.
- The dependency pin is not committed (`.gitignore:13-14`), so a clean clone resolves whatever `go mod tidy` selects and the tested versions drift from `test/go.mod`.
- Not part of CI, so nothing enforces it on a pull request.

### Neutral

- The test writes real state under `terraform/` and real objects into LocalStack; it cannot run at the same time as `make apply` in the same directory.

## Alternatives considered

- **`terraform test` with `run` blocks.** HCL-only, no Go module, and capable of apply/destroy phases; not adopted because the harness would still need the same Vault token and retry plumbing that Terratest already provides, and the repository would carry two test styles.
- **Plan-only verification.** Fast, and already the CI gate (`ci.yml:208-212`), but a plan cannot catch apply-time failures such as the provisioner returning non-zero or the volume failing to attach.
- **`terraform validate` plus Checkov only.** Static and cheap, but it proves nothing about the emulator, the provisioner or the outputs.

## References

- `test/terraform_test.go`
- `test/go.mod`
- `terraform/outputs.tf`
- `terraform/main.tf`
- `Makefile`
- `scripts/bootstrap.sh`
- `.gitignore`
- `.github/workflows/ci.yml`
