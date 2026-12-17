import json
import logging
import os
from datetime import datetime, timezone
from urllib.parse import unquote_plus

import boto3

logger = logging.getLogger()
logger.setLevel(logging.INFO)

s3_client = boto3.client("s3")
DATA_BUCKET = os.environ.get("DATA_BUCKET", "")
ENVIRONMENT = os.environ.get("ENVIRONMENT", "dev")


def handler(event: dict, context) -> dict:
    """Process S3 ObjectCreated events and write a JSON summary to processed/."""
    records = event.get("Records", [])
    processed_keys = []

    for record in records:
        s3_info = record.get("s3", {})
        bucket = s3_info.get("bucket", {}).get("name", DATA_BUCKET)
        key = unquote_plus(s3_info.get("object", {}).get("key", ""))
        size = s3_info.get("object", {}).get("size", 0)

        if not bucket or not key:
            continue

        logger.info(
            "Processing object s3://%s/%s (%d bytes) in %s",
            bucket,
            key,
            size,
            ENVIRONMENT,
        )

        filename = os.path.basename(key)
        output_key = f"processed/{filename}.summary.json"
        summary = {
            "source_bucket": bucket,
            "source_key": key,
            "size_bytes": size,
            "environment": ENVIRONMENT,
            "processed_at": datetime.now(timezone.utc).isoformat(),
            "request_id": getattr(context, "aws_request_id", "local"),
        }

        s3_client.put_object(
            Bucket=bucket,
            Key=output_key,
            Body=json.dumps(summary, indent=2).encode("utf-8"),
            ContentType="application/json",
        )
        processed_keys.append(output_key)

    return {
        "statusCode": 200,
        "body": json.dumps({"processed": processed_keys}),
    }
