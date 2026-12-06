# prod environment for app-four.
#
# The deploy workflow always passes -var-file, so every root needs one for each
# environment it can be dispatched with. Only the per-environment values live
# here; every other input keeps its default from variables.tf. A non-prod
# environment also needs its own AWS account or region, because the bucket,
# queue, function and table names are global to the account; see
# "Environments" in the README.
tags = {
  Environment = "prod"
  Project     = "terraform-aws-modular"
}
