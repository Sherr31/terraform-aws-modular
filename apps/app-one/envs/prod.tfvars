# prod environment for app-one.
#
# Each environment has its own state key
# (envs/prod/apps/app-one/terraform.tfstate) and its own variable set, so the
# deploy workflow can target one without touching another. The stacks discover
# each other by resource name, so a non-prod environment also needs its own AWS
# account or region; see "Environments" in the README.
ecr_image_tag = "14af4dbaa581eab346b98afc776b42821dc841b3"

tags = {
  Environment = "prod"
  Project     = "terraform-aws-modular"
}
