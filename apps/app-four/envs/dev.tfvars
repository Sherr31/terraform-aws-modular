# dev environment for app-four.
#
# Same defaults as prod except the environment tag. The resource names are
# fixed per stack, so run this in its own AWS account or region; see
# "Environments" in the README.
tags = {
  Environment = "dev"
  Project     = "terraform-aws-modular"
}
