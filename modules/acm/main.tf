resource "aws_acm_certificate" "this" {
  domain_name               = var.domain_name
  subject_alternative_names = var.subject_alternative_names
  validation_method         = "DNS"

  # The certificate is replaced when its names change, and the ALB listener
  # references the new one before the old is destroyed.
  lifecycle {
    create_before_destroy = true
  }

  tags = merge(var.tags, {
    Name      = var.domain_name
    ManagedBy = "Terraform"
    Module    = "acm"
  })
}

resource "aws_route53_record" "validation" {
  for_each = {
    for option in aws_acm_certificate.this.domain_validation_options : option.domain_name => option
  }

  zone_id         = var.hosted_zone_id
  name            = each.value.resource_record_name
  type            = each.value.resource_record_type
  records         = [each.value.resource_record_value]
  ttl             = 60
  allow_overwrite = true
}

# Blocks until ACM has actually observed the DNS records; without this the ALB
# listener could be created against an unvalidated certificate.
resource "aws_acm_certificate_validation" "this" {
  certificate_arn         = aws_acm_certificate.this.arn
  validation_record_fqdns = [for record in aws_route53_record.validation : record.fqdn]
}
