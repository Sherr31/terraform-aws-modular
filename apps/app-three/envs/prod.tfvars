# prod environment for app-three.
#
# Each environment has its own state key
# (envs/prod/apps/app-three/terraform.tfstate) and its own variable set, so the
# deploy workflow can target one without touching another. The stacks discover
# each other by resource name, so a non-prod environment also needs its own AWS
# account or region; see "Environments" in the README.
ecr_image_tag = "8982e4e27181b4e67f469d11862ffd49d232bc03"

tags = {
  Environment = "prod"
  Project     = "terraform-aws-modular"
}
