# staging environment for app-two.
#
# Each environment has its own state key
# (envs/staging/apps/app-two/terraform.tfstate) and its own variable set, so the
# deploy workflow can target one without touching another. The stacks discover
# each other by resource name, so a non-prod environment also needs its own AWS
# account or region; see "Environments" in the README.
tags = {
  Environment = "staging"
  Project     = "terraform-aws-modular"
}
