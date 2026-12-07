terraform {
  # The bucket name comes from the git-ignored infra/backend.hcl:
  # terraform init -backend-config=../../backend.hcl
  backend "s3" {
    key          = "envs/dev/terraform.tfstate"
    region       = "eu-central-1"
    encrypt      = true
    use_lockfile = true
  }
}
