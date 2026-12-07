# prod environment for app-one.
#
# Each environment has its own state key
# (envs/prod/apps/app-one/terraform.tfstate) and its own variable set, so the
# deploy workflow can target one without touching another. The stacks discover
# each other by resource name, so a non-prod environment also needs its own AWS
# account or region; see "Environments" in the README.
ecr_image_tag = "df12164aa4aa19c650eab201a84eb2e57dbab672"

tags = {
  Environment = "prod"
  Project     = "terraform-aws-modular"
}
