# 0004. Molecule for Ansible roles

- Status: Accepted
- Date: 2026-11-28
- Deciders: Andreia Valente

## Context

`ansible/molecule/default/molecule.yml` tests the playbook in a container: Docker driver (lines 4–5), one platform from `geerlingguy/docker-amazonlinux2023-ansible` with `pre_build_image: true`, `privileged: true` and `/sys/fs/cgroup` mounted read-write (lines 6–17), an Ansible provisioner with `ANSIBLE_COLLECTIONS_PATH=../../collections` (lines 18–22), and the Ansible verifier (lines 29–30).

`converge.yml` imports `../../playbooks/app.yml` (line 2), which chains seven playbooks — user, firewalld, docker, fluentbit, node_exporter, nginx, deploy_app (`playbooks/app.yml:2-8`) — that apply the roles from the local `devops.core` collection.

`verify.yml` runs only two commands, `nginx -v` and `docker -v` (lines 5–16). The role tasks that start services are explicitly skipped inside containers, e.g. nginx (`roles/nginx/tasks/main.yml:8-15`), docker (`roles/docker/tasks/main.yml:9-15`), firewalld, fluentbit and node_exporter all carry `when: ansible_virtualization_type | default('') not in ['docker', 'container']`. So the suite proves that packages install and configuration converges, not that services run: idempotency comes from Molecule's own `idempotence` step (a second converge that must report zero changes), not from `verify.yml`.

`make test-ansible` (`Makefile:39-42`) installs `ansible.posix` into `collections/` and runs `sudo .venv/bin/molecule test`.

## Decision

Test the Ansible playbook by converging it for real in an Amazon Linux 2023 container and re-converging to prove idempotency, rather than trusting `ansible-playbook --check`.

The container is the unit: `molecule test` creates the platform from the prebuilt image, converges the whole application playbook, re-runs it for idempotency, runs `verify.yml`, then destroys the instance.

## Consequences

### Positive

- Package installs actually happen (`dnf`), along with `get_url`, `unarchive` and `copy`, none of which `--check` validates on a fresh image.
- The second converge catches non-idempotent tasks — the failure mode that makes a playbook slow and unpredictable on a real host, and the one most likely in hand-written roles.
- A disposable base image and a destroy step, so a broken role cannot leak state onto the workstation.
- It is the only automated exercise of the roles at all: CI lints them but never runs them (`ci.yml:126-132`).

### Negative

- A third toolchain: `ansible/requirements.txt` pulls molecule, `molecule-plugins[docker]`, ansible-lint and yamllint into a Python venv, and the run also needs a Docker daemon and privileged containers.
- `Makefile:42` uses `sudo` for Molecule, so the test inherits whatever Docker context and permissions root has.
- The image is referenced by tag only (`molecule.yml:8`), not by digest, and it is a third-party build rather than a plain `amazonlinux:2023`.
- Service state is not asserted and the service tasks are skipped in containers, so a role that installs a package but has a broken unit file still passes.
- The playbook needs the role's SSH public key: `roles/user/defaults/main.yml:7` points at `keys/devops.pub`, and `.gitignore:30` ignores `ansible/playbooks/keys/`, so a clean clone cannot converge the playbook until the key is recreated.
- Not run in CI, and it depends on Galaxy/registry network access for `ansible.posix` on a fresh machine.

### Neutral

- Molecule verifies with Ansible, so there is no second assertion framework to learn.

## Alternatives considered

- **`ansible-playbook --check` against a container.** No Molecule dependency, but check mode skips or reports rather than installs, cannot confirm package availability, and is a poor idempotency signal.
- **`ansible-lint` and `--syntax-check` only.** Already in CI and cheap, but static: it cannot catch a task that fails at runtime or one that changes state on every run.
- **A hand-written Docker plus shell script.** Fewer moving parts than Molecule, but it re-implements instance lifecycle, inventory and idempotency checking.

## References

- `ansible/molecule/default/molecule.yml`
- `ansible/molecule/default/converge.yml`
- `ansible/molecule/default/verify.yml`
- `ansible/playbooks/app.yml`
- `ansible/collections/ansible_collections/devops/core/roles/nginx/tasks/main.yml`
- `ansible/collections/ansible_collections/devops/core/roles/user/defaults/main.yml`
- `ansible/requirements.txt`
- `ansible/ansible.cfg`
- `Makefile`
- `.github/workflows/ci.yml`
- `.gitignore`
