variable "aws_region" {
  description = "AWS region for resources"
  type        = string
  default     = "us-east-1"
}

variable "alert_email" {
  description = "Email address for SNS security alert notifications"
  type        = string
}

variable "trail_name" {
  description = "Name for the CloudTrail trail"
  type        = string
  default     = "security-monitoring-trail"
}

variable "s3_bucket_prefix" {
  description = "Prefix for the CloudTrail S3 bucket name"
  type        = string
  default     = "cloudtrail-logs"
}
