output "s3_data_bucket_name" {
  description = "Name of the encrypted S3 data bucket."
  value       = aws_s3_bucket.data.bucket
}

output "s3_access_logs_bucket_name" {
  description = "Name of the S3 access logging bucket."
  value       = aws_s3_bucket.access_logs.bucket
}

output "ecr_repository_url" {
  description = "ECR repository URL for the Lambda container image."
  value       = aws_ecr_repository.lambda_app.repository_url
}

output "lambda_function_arn" {
  description = "ARN of the deployed Lambda processor function."
  value       = aws_lambda_function.processor.arn
}

output "lambda_role_arn" {
  description = "ARN of the least-privilege IAM execution role."
  value       = aws_iam_role.lambda_exec.arn
}

output "kms_key_arn" {
  description = "ARN of the customer-managed KMS key."
  value       = aws_kms_key.main.arn
}
