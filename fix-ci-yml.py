"""Corrige .github/workflows/ci.yml: tag do trivy + pin da versão do Terraform.
Idempotente: pode ser corrido várias vezes sem duplicar blocos."""
import re
import sys
import pathlib

p = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else ".github/workflows/ci.yml")
s = p.read_text(encoding="utf-8")
orig = s

# 1) tag do trivy: as tags reais têm prefixo "v"
s = s.replace("aquasecurity/trivy-action@0.28.0", "aquasecurity/trivy-action@v0.36.0")

# 2) fixar a versão do Terraform, apenas onde ainda não há "with:"
PIN = (
    '          # O CI tem de usar uma versão que satisfaça required_version\n'
    '          # em terraform/versions.tf ("~> 1.14.0"). Sem pin, a action instala\n'
    '          # a última release e o init falha a validar a constraint.\n'
    '          terraform_version: "1.14.6"\n'
)
pattern = re.compile(
    r"(      - name: Setup Terraform\n"
    r"        uses: hashicorp/setup-terraform@v3\n)"
    r"(?!        with:)"
)
s, n = pattern.subn(lambda m: m.group(1) + "        with:\n" + PIN, s)

if s != orig:
    p.write_text(s, encoding="utf-8")
    print(f"alterado: {p} | setups fixados: {n}")
else:
    print("nada a alterar — já estava correcto")
