variable "aws_region" {
  description = "AWS region to deploy resources into."
  type        = string
  default     = "us-east-1"
}

variable "project_name" {
  description = "Short project identifier used as a naming prefix."
  type        = string
  default     = "devsecops-demo"
}

variable "environment" {
  description = "Deployment environment name (e.g., dev, staging, prod)."
  type        = string
  default     = "dev"
}

variable "image_tag" {
  description = "Docker image tag in ECR to deploy to Lambda."
  type        = string
  default     = "latest"
}

variable "lambda_memory_size" {
  description = "Memory allocation (MB) for the Lambda function."
  type        = number
  default     = 256
}

variable "lambda_timeout" {
  description = "Timeout (seconds) for the Lambda function."
  type        = number
  default     = 30
}

variable "lambda_reserved_concurrency" {
  description = "Reserved concurrent executions for the Lambda function."
  type        = number
  default     = 5
}

variable "log_retention_days" {
  description = "CloudWatch Logs retention period in days."
  type        = number
  default     = 365
}
