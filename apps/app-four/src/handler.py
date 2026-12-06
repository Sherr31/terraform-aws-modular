"""Consumer for the S3 -> SQS -> Lambda -> DynamoDB pipeline.

S3 cannot invoke a function directly, so it publishes object-created events to
an SQS queue and this function polls it. The queue's redrive policy moves a
message to the dead-letter queue after repeated failures, which keeps a broken
object from silently disappearing.

Parsing is kept in pure functions with no AWS client, so the test suite runs
without credentials, network access, or a database. boto3 is imported inside
the I/O helpers because the Lambda runtime already provides it.
"""

import hashlib
import json
import os
import urllib.parse

# Its objects larger than this are recorded without being read.
MAX_OBJECT_BYTES = 1024 * 1024


def parse_s3_event(payload):
    """Return the objects described by a single S3 event.

    Accepts either the decoded event or the JSON string SQS delivers.
    """
    if isinstance(payload, (str, bytes)):
        payload = json.loads(payload)

    if not isinstance(payload, dict):
        return []

    objects = []

    for record in payload.get("Records") or []:
        s3 = record.get("s3") or {}
        bucket = (s3.get("bucket") or {}).get("name")
        obj = s3.get("object") or {}
        key = obj.get("key")

        if not bucket or not key:
            continue

        objects.append(
            {
                "bucket": bucket,
                # S3 URL-encodes the key in the event, and encodes a space as
                # "+", so unquote_plus is required rather than unquote.
                "key": urllib.parse.unquote_plus(key),
                "size": int(obj.get("size") or 0),
                "etag": str(obj.get("eTag") or "").strip('"'),
                "event_name": record.get("eventName", ""),
                "event_time": record.get("eventTime", ""),
            }
        )

    return objects


def parse_queue_event(event):
    """Flatten an SQS batch into the objects its messages describe."""
    objects = []

    for record in (event or {}).get("Records") or []:
        if not isinstance(record, dict):
            continue

        body = record.get("body")
        if not body:
            continue

        try:
            objects.extend(parse_s3_event(body))
        except json.JSONDecodeError:
            # A malformed message is not retried forever here: leaving it
            # unacknowledged lets the queue's redrive policy take it to the DLQ.
            continue

    return objects


def record_id(obj):
    """Stable primary key, so reprocessing an object replaces its item."""
    return f"{obj['bucket']}/{obj['key']}"


def build_item(obj, digest, ingested_at):
    """Build the DynamoDB item stored for one object."""
    return {
        "id": record_id(obj),
        "bucket": obj["bucket"],
        "key": obj["key"],
        "size": obj["size"],
        "etag": obj["etag"],
        "digest": digest,
        "event_name": obj["event_name"],
        "event_time": obj["event_time"],
        "ingested_at": ingested_at,
    }


def _read_object(bucket, key):
    """Read an object's bytes through the runtime's boto3."""
    import boto3

    response = boto3.client("s3").get_object(Bucket=bucket, Key=key)
    return response["Body"].read()


def _put_item(item):
    """Persist one item in the table named by TABLE_NAME."""
    import boto3

    boto3.resource("dynamodb").Table(os.environ["TABLE_NAME"]).put_item(Item=item)


def lambda_handler(event, context):
    """Process a batch of queue messages and report what happened."""
    processed = 0
    skipped = 0
    ingested_at = getattr(context, "aws_request_id", None) or "unknown"

    for obj in parse_queue_event(event):
        if obj["size"] > MAX_OBJECT_BYTES:
            # Large objects are acknowledged rather than retried: the queue
            # would otherwise spin on them until the DLQ swallowed the message.
            skipped += 1
            continue

        digest = hashlib.sha256(_read_object(obj["bucket"], obj["key"])).hexdigest()
        _put_item(build_item(obj, digest, ingested_at))
        processed += 1

    return {"processed": processed, "skipped": skipped}
