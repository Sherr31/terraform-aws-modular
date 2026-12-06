"""Tests for the S3 -> SQS -> Lambda -> DynamoDB consumer.

The parser and item builder are pure, and the two I/O helpers are monkeypatched,
so the suite needs no AWS credentials and no DynamoDB table.
"""

import hashlib
import json

import pytest

import handler


def s3_event(key="uploads/report.txt", bucket="landing-bucket", size=11, etag="abc123"):
    return {
        "Records": [
            {
                "eventName": "ObjectCreated:Put",
                "eventTime": "2026-12-07T00:00:00.000Z",
                "s3": {
                    "bucket": {"name": bucket},
                    "object": {"key": key, "size": size, "eTag": etag},
                },
            }
        ]
    }


def queue_event(*bodies):
    return {"Records": [{"messageId": str(i), "body": body} for i, body in enumerate(bodies)]}


def test_parse_s3_event_reads_the_object():
    (obj,) = handler.parse_s3_event(s3_event())

    assert obj["bucket"] == "landing-bucket"
    assert obj["key"] == "uploads/report.txt"
    assert obj["size"] == 11
    assert obj["event_name"] == "ObjectCreated:Put"


def test_parse_s3_event_accepts_the_json_string_sqs_delivers():
    (obj,) = handler.parse_s3_event(json.dumps(s3_event()))

    assert obj["key"] == "uploads/report.txt"


@pytest.mark.parametrize(
    "encoded, decoded",
    [
        ("uploads/my%20report.txt", "uploads/my report.txt"),
        ("uploads/my+report.txt", "uploads/my report.txt"),
        ("uploads/2026%2F12%2Freport.txt", "uploads/2026/12/report.txt"),
    ],
)
def test_parse_s3_event_decodes_encoded_keys(encoded, decoded):
    (obj,) = handler.parse_s3_event(s3_event(key=encoded))

    assert obj["key"] == decoded


def test_parse_s3_event_strips_etag_quotes():
    (obj,) = handler.parse_s3_event(s3_event(etag='"abc123"'))

    assert obj["etag"] == "abc123"


def test_parse_s3_event_ignores_records_without_an_object():
    event = {"Records": [{"eventName": "s3:TestEvent"}, {"s3": {"bucket": {"name": "b"}}}]}

    assert handler.parse_s3_event(event) == []


def test_parse_s3_event_tolerates_a_non_dict_payload():
    assert handler.parse_s3_event([]) == []


def test_parse_queue_event_flattens_every_message():
    objects = handler.parse_queue_event(
        queue_event(json.dumps(s3_event(key="a.txt")), json.dumps(s3_event(key="b.txt")))
    )

    assert [obj["key"] for obj in objects] == ["a.txt", "b.txt"]


def test_parse_queue_event_skips_malformed_messages():
    objects = handler.parse_queue_event(queue_event("not json", json.dumps(s3_event())))

    assert [obj["key"] for obj in objects] == ["uploads/report.txt"]


def test_parse_queue_event_handles_an_empty_batch():
    assert handler.parse_queue_event({}) == []


def test_build_item_uses_a_stable_id_per_object():
    (obj,) = handler.parse_s3_event(s3_event(key="uploads/report.txt"))
    item = handler.build_item(obj, "digest", "request-id")

    assert item["id"] == "landing-bucket/uploads/report.txt"
    assert item["digest"] == "digest"
    assert item["ingested_at"] == "request-id"


def test_build_item_id_is_unchanged_when_the_object_is_reprocessed():
    first = handler.build_item(handler.parse_s3_event(s3_event())[0], "one", "r1")
    second = handler.build_item(handler.parse_s3_event(s3_event())[0], "two", "r2")

    assert first["id"] == second["id"]


def test_lambda_handler_writes_one_item_per_object(monkeypatch):
    written = []
    monkeypatch.setattr(handler, "_read_object", lambda bucket, key: b"payload")
    monkeypatch.setattr(handler, "_put_item", written.append)

    result = handler.lambda_handler(
        queue_event(json.dumps(s3_event(key="a.txt")), json.dumps(s3_event(key="b.txt"))),
        None,
    )

    assert result == {"processed": 2, "skipped": 0}
    assert [item["key"] for item in written] == ["a.txt", "b.txt"]
    assert written[0]["digest"] == hashlib.sha256(b"payload").hexdigest()


def test_lambda_handler_skips_objects_over_the_size_limit(monkeypatch):
    written = []
    monkeypatch.setattr(handler, "_read_object", lambda bucket, key: b"payload")
    monkeypatch.setattr(handler, "_put_item", written.append)

    oversized = handler.MAX_OBJECT_BYTES + 1
    result = handler.lambda_handler(
        queue_event(json.dumps(s3_event(size=oversized))), None
    )

    assert result == {"processed": 0, "skipped": 1}
    assert written == []


def test_lambda_handler_does_no_io_for_an_empty_batch(monkeypatch):
    def fail(*args, **kwargs):
        raise AssertionError("no I/O expected for an empty batch")

    monkeypatch.setattr(handler, "_read_object", fail)
    monkeypatch.setattr(handler, "_put_item", fail)

    assert handler.lambda_handler({"Records": []}, None) == {"processed": 0, "skipped": 0}
