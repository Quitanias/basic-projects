# DevOps & SRE Local Simulation Environment 🚀

Welcome to my Reliability Engineering and Infrastructure Automation laboratory!

This project was built from scratch to simulate a complete and functional AWS environment, executed 100% locally. It demonstrates advanced skills in **Infrastructure as Code (IaC)**, **Configuration Management**, **Secrets Management**, and, most importantly, **Automated Testing (Continuous Verification)**.

The core idea is to showcase a real operational lifecycle (Day 0, Day 1, and Day 2) in a lean way, orchestrating industry-standard tools without the need to spend on public cloud during development.

---

## 🏗️ Architecture and Overview

The project is divided into clear domains of responsibility:

1. **Bootstrap (Environment Preparation)**: A _Bash_ script orchestrates the creation of Docker containers to simulate the ecosystem (LocalStack and HashiCorp Vault), serving as the foundation for the infrastructure.
2. **Provisioning (Terraform)**: Terraform modules provision simulated AWS resources (EC2, EBS and, in the `prod` workspace, RDS) reading secrets from Vault's KV v2 engine. The generated database password is never persisted: it is written with write-only arguments and read back as an ephemeral value (ADR 0002). The default local flow creates EC2 + EBS; the RDS module is `count = 0` outside `prod` and needs LocalStack Pro.
3. **Configuration (Ansible)**: A suite of Ansible playbooks (organized in a _Roles_ and _Collections_ architecture) is triggered right after server creation. It installs and configures Nginx, Docker, FluentBit, Node Exporter, and applies local Firewall rules on Amazon Linux.
4. **Governance and Pipeline (CI/CD)**: A workflow configured in GitHub Actions performing dozens of continuous security validations and standard checks.

---

## 🛠️ Technology Stack

| Category | Technology | Purpose in the Project |
| :--- | :--- | :--- |
| **Cloud Provider (Local)** | `LocalStack` | Emulation of AWS services (the bootstrap enables EC2, S3, IAM and STS; RDS needs the Pro image). |
| **IaC** | `Terraform` | Declarative infrastructure provisioning and local modules. |
| **Config Management** | `Ansible` | Idempotent post-provisioning configuration (Nginx, Docker, Security). |
| **Secret Management** | `HashiCorp Vault` | KV v2 secrets read by Terraform; the database password is generated and kept ephemeral. |
| **Task Automation** | `Make / Bash` | Simplified orchestration of dependencies and commands (`Makefile`). |
| **Quality & Security** | `TFLint`, `Checkov`, `Trivy` | Static analysis, linting, and a filesystem/dependency vulnerability scan of the repository (not an image scan). |
| **CI/CD** | `GitHub Actions` | Declarative pipeline executing continuous integration (Lint, Format, Plan, Trivy). |

---

## 🧪 Testing Strategy (Shift-Left Testing)

The main complexity and differential of this repository lie in quality assurance. Unlike IaC projects that simply "apply" the code and blindly trust the execution, here we implement rigorous validations at both ends:

### 1. Testing Infrastructure: Terratest (Go) 🟩
Using the Gruntwork library, we wrote unit tests in **Golang** (`test/terraform_test.go`).
- **How it works:** The test initializes the Terraform module, runs `apply` passing the environment variables, and retrieves the *HCL Outputs*.
- **What we validate:** That the instance was created with a non-empty private IP and that the EBS volume output is present. The attachment itself is applied but not read back — an honest limit of the current test.
- Finally, a `defer Destroy` cleans up the environment, honoring TDD practices in infrastructure.

### 2. Testing Configuration: Molecule (Docker/Ansible) 🐳
The behavior of the Ansible *roles* is tested in isolation by **Molecule**.
- **How it works:** Molecule starts a prebuilt `geerlingguy/docker-amazonlinux2023-ansible` container (`pre_build_image: true`), applies the playbook, and runs it a second time.
- **What we validate:** Molecule's idempotence step is what proves the second run changes nothing. `verify.yml` only checks that `nginx` and `docker` answer `-v`; the service-start tasks are skipped inside containers, so systemd state is not asserted.

---

## 🚀 How to Run

Everything in the repository has been wrapped via `Make` to ensure the best development experience.

### 1. Requirements
- Docker and Docker Compose installed.
- Go (for Infrastructure tests).
- Python 3 / Pip (for Ansible and Molecule).
- Terraform CLI.
- Hashicorp Vault CLI.

### 2. Spinning up the infrastructure and testing

```bash
# 1. Spin up the base containers and generate the secrets
make bootstrap

# IMPORTANT: Load the Vault token into your current session
source scripts/bootstrap.sh

# 2. Initialize Terraform and generate resources
make init
make plan
make apply

# 3. Test Configuration automations (Ansible):
make test-ansible

# 4. Test Infrastructure automations (Terraform):
make test-tf

# 5. Destroy the infrastructure generated by Terraform
make destroy

# 6. Shut down simulator containers and perform a clean sweep
make clean
```

---

## Architecture decisions

The trade-offs behind this lab — why LocalStack instead of a real AWS account, why one Vault read
stays a `data` source while the password is `ephemeral`, why Terratest and Molecule are both in the
pipeline — are recorded in [`docs/adr/`](docs/adr/).

## License

MIT — see [LICENSE](LICENSE).
