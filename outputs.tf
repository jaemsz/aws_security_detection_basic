output "sns_topic_arn" {
  description = "ARN of the security alerts SNS topic"
  value       = aws_sns_topic.security_alerts.arn
}

output "cloudtrail_arn" {
  description = "ARN of the CloudTrail trail"
  value       = aws_cloudtrail.main.arn
}

output "s3_bucket_name" {
  description = "Name of the CloudTrail S3 bucket"
  value       = aws_s3_bucket.cloudtrail.id
}

output "cloudwatch_log_group_name" {
  description = "Name of the CloudWatch log group for CloudTrail"
  value       = aws_cloudwatch_log_group.cloudtrail.name
}

output "glue_database_name" {
  description = "Name of the Glue catalog database for CloudTrail logs"
  value       = aws_glue_catalog_database.cloudtrail.name
}

output "athena_workgroup_name" {
  description = "Name of the Athena workgroup for querying CloudTrail"
  value       = aws_athena_workgroup.cloudtrail.name
}

output "athena_table_name" {
  # The table name is derived from the S3 bucket name with hyphens replaced by underscores,
  # prefixed by the Glue database name. e.g. "cloudtrail_logs.cloudtrail_logs_123456789012"
  description = "Name of the Athena table for CloudTrail logs (database.table), derived from the S3 bucket name"
  value       = "${aws_glue_catalog_database.cloudtrail.name}.${replace(aws_s3_bucket.cloudtrail.id, "-", "_")}"
}
