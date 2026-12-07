# prod environment for app-two.
#
# Each environment has its own state key
# (envs/prod/apps/app-two/terraform.tfstate) and its own variable set, so the
# deploy workflow can target one without touching another. The stacks discover
# each other by resource name, so a non-prod environment also needs its own AWS
# account or region; see "Environments" in the README.
ecr_image_tag = "617f3b114da634835fafd27c47321605375908f1"

tags = {
  Environment = "prod"
  Project     = "terraform-aws-modular"
}
