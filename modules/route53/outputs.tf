output "record_name" {
  description = "Name of the created alias record"
  value       = aws_route53_record.this.name
}

output "record_fqdn" {
  description = "Fully qualified name of the created record"
  value       = aws_route53_record.this.fqdn
}
