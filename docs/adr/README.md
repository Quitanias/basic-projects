# Architecture Decision Records

| Number | Title | Status |
| --- | --- | --- |
| [0001](0001-localstack-instead-of-real-aws.md) | LocalStack instead of a real AWS account | Accepted |
| [0002](0002-vault-data-read-for-username-vs-ephemeral-password.md) | Vault username as a data source, password as an ephemeral write-only value | Accepted |
| [0003](0003-terratest-for-infrastructure-verification.md) | Terratest for infrastructure verification | Accepted |
| [0004](0004-molecule-for-ansible-roles.md) | Molecule for Ansible roles | Accepted |
| [0005](0005-ci-as-a-security-gate.md) | CI as a security gate | Accepted |

These records document the trade-offs behind this lab: an AWS-shaped Terraform graph pointed at LocalStack, secrets read from a local Vault with the password kept ephemeral, Go tests that apply and destroy the stack, Molecule runs that converge the Ansible playbook in a container, and a push/PR pipeline that lints, scans and plans without cloud credentials. They describe what the code does today, including its limits — an RDS module gated to the `prod` workspace because LocalStack Community Edition does not emulate RDS, state kept local and unlocked, and tests that run from the Makefile rather than in CI.
