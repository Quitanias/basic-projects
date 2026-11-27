plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "aws" {
  enabled = true
  source  = "github.com/terraform-linters/tflint-ruleset-aws"
  version = "0.40.0"
}

# The lab runs against LocalStack, so a few provider-agnostic rules are noise
# here. Each exception is deliberate, not a blanket disable.
rule "terraform_required_version" {
  enabled = false
}
