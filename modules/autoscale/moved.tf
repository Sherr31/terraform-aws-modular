moved {
  from = aws_iam_role.this
  to   = module.app_role.aws_iam_role.this
}

moved {
  from = aws_iam_role_policy_attachment.ssm_managed_instance_core
  to   = module.app_role.aws_iam_role_policy_attachment.this["arn:aws:iam::aws:policy/AmazonSSMManagedInstanceCore"]
}

moved {
  from = aws_iam_instance_profile.this
  to   = module.app_role.aws_iam_instance_profile.this[0]
}

