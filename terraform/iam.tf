# ------------------------------------------------------------------------------
# Least-Privilege IAM Role for Lambda Execution
# ------------------------------------------------------------------------------

data "aws_iam_policy_document" "lambda_assume_role" {
  statement {
    sid     = "AllowLambdaServiceAssumeRole"
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "lambda_exec" {
  name               = "${local.name_prefix}-lambda-exec-role"
  assume_role_policy = data.aws_iam_policy_document.lambda_assume_role.json
}

data "aws_iam_policy_document" "lambda_permissions" {
  statement {
    sid    = "AllowCloudWatchLogging"
    effect = "Allow"

    actions = [
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["${aws_cloudwatch_log_group.lambda.arn}:*"]
  }

  statement {
    sid    = "AllowS3ReadIncomingWriteProcessed"
    effect = "Allow"

    actions = [
      "s3:GetObject",
      "s3:HeadObject",
    ]
    resources = ["${aws_s3_bucket.data.arn}/incoming/*"]
  }

  statement {
    sid    = "AllowS3WriteProcessed"
    effect = "Allow"

    actions = [
      "s3:PutObject",
    ]
    resources = ["${aws_s3_bucket.data.arn}/processed/*"]
  }

  statement {
    sid    = "AllowKMSDataKeyUsage"
    effect = "Allow"

    actions = [
      "kms:Decrypt",
      "kms:GenerateDataKey",
    ]
    resources = [aws_kms_key.main.arn]
  }

  statement {
    sid    = "AllowSQSDeadLetterQueueSend"
    effect = "Allow"

    actions = [
      "sqs:SendMessage",
    ]
    resources = [aws_sqs_queue.lambda_dlq.arn]
  }

  statement {
    sid    = "AllowXRayTracing"
    effect = "Allow"

    actions = [
      "xray:PutTraceSegments",
      "xray:PutTelemetryRecords",
    ]
    resources = ["arn:aws:xray:${var.aws_region}:${data.aws_caller_identity.current.account_id}:*"]
  }
}

resource "aws_iam_policy" "lambda_permissions" {
  name        = "${local.name_prefix}-lambda-policy"
  description = "Least-privilege permissions for ${local.name_prefix} Lambda processor"
  policy      = data.aws_iam_policy_document.lambda_permissions.json
}

resource "aws_iam_role_policy_attachment" "lambda_permissions" {
  role       = aws_iam_role.lambda_exec.name
  policy_arn = aws_iam_policy.lambda_permissions.arn
}
