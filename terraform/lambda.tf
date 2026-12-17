# ------------------------------------------------------------------------------
# CloudWatch Log Group & SQS Dead-Letter Queue
# ------------------------------------------------------------------------------

resource "aws_cloudwatch_log_group" "lambda" {
  name              = "/aws/lambda/${local.name_prefix}-processor"
  retention_in_days = var.log_retention_days
  kms_key_id        = aws_kms_key.main.arn
}

resource "aws_sqs_queue" "lambda_dlq" {
  name                      = "${local.name_prefix}-lambda-dlq"
  kms_master_key_id         = aws_kms_key.main.arn
  message_retention_seconds = 1209600
}

# ------------------------------------------------------------------------------
# Containerized AWS Lambda Function
# ------------------------------------------------------------------------------

resource "aws_lambda_function" "processor" {
  # checkov:skip=CKV_AWS_117:Lambda only accesses AWS APIs (S3/SQS/KMS) and does not require VPC access.
  # checkov:skip=CKV_AWS_272:Code signing configurations are not supported for container image Lambda functions.
  function_name                  = "${local.name_prefix}-processor"
  role                           = aws_iam_role.lambda_exec.arn
  package_type                   = "Image"
  image_uri                      = "${aws_ecr_repository.lambda_app.repository_url}:${var.image_tag}"
  memory_size                    = var.lambda_memory_size
  timeout                        = var.lambda_timeout
  reserved_concurrent_executions = var.lambda_reserved_concurrency
  kms_key_arn                    = aws_kms_key.main.arn

  tracing_config {
    mode = "Active"
  }

  dead_letter_config {
    target_arn = aws_sqs_queue.lambda_dlq.arn
  }

  environment {
    variables = {
      DATA_BUCKET = aws_s3_bucket.data.bucket
      ENVIRONMENT = var.environment
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.lambda,
    aws_iam_role_policy_attachment.lambda_permissions,
  ]
}

resource "aws_lambda_permission" "allow_s3" {
  statement_id   = "AllowExecutionFromS3Bucket"
  action         = "lambda:InvokeFunction"
  function_name  = aws_lambda_function.processor.function_name
  principal      = "s3.amazonaws.com"
  source_arn     = aws_s3_bucket.data.arn
  source_account = data.aws_caller_identity.current.account_id
}
