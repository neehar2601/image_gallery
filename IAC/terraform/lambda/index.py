import boto3
import os
import json
from urllib.parse import quote

s3 = boto3.client("s3")

BUCKET_NAME = os.environ["BUCKET_NAME"]
CLOUDFRONT_DOMAIN = os.environ["CLOUDFRONT_DOMAIN"]

# Images — all common formats including HEIC/HEIF, raw, and vector
IMAGE_EXTENSIONS = {
    ".jpg", ".jpeg", ".png", ".gif", ".webp", ".avif",
    ".bmp", ".tiff", ".tif", ".ico", ".svg",
    ".heic", ".heif",
    ".raw", ".arw", ".cr2", ".nef", ".orf", ".dng",
}

# Videos — all browser-playable and common container formats
VIDEO_EXTENSIONS = {
    ".mp4", ".webm", ".ogg", ".mov", ".avi",
    ".mkv", ".flv", ".wmv", ".m4v", ".3gp",
}

ALLOWED_EXTENSIONS = IMAGE_EXTENSIONS | VIDEO_EXTENSIONS


def lambda_handler(event, context):
    query_params = event.get("queryStringParameters") or {}

    # Optional server-side prefix filter. Example: ?prefix=images/24-25/
    requested_prefix = query_params.get("prefix", "").strip()

    if requested_prefix:
        prefix = requested_prefix if requested_prefix.endswith("/") else requested_prefix + "/"
    else:
        prefix = ""

    paginator = s3.get_paginator("list_objects_v2")
    media = []

    try:
        for page in paginator.paginate(Bucket=BUCKET_NAME, Prefix=prefix):
            for obj in page.get("Contents", []):
                key = obj["Key"]

                # Skip folder pseudo-objects (keys ending with /)
                if key.endswith("/"):
                    continue

                ext = "." + key.rsplit(".", 1)[-1].lower() if "." in key else ""

                if ext in ALLOWED_EXTENSIONS:
                    encoded_key = quote(key, safe="/")
                    cloudfront_url = f"https://{CLOUDFRONT_DOMAIN}/{encoded_key}"

                    media.append({
                        "key": key,
                        "url": cloudfront_url,
                    })

        return {
            "statusCode": 200,
            "headers": {
                "Content-Type": "application/json",
                "Access-Control-Allow-Origin": "*",
                "Cache-Control": "no-store",
            },
            "body": json.dumps({"images": media}),
        }

    except Exception as error:
        print(f"Error listing objects: {error}")

        return {
            "statusCode": 500,
            "headers": {
                "Content-Type": "application/json",
                "Access-Control-Allow-Origin": "*",
            },
            "body": json.dumps({"error": "Unable to list gallery media"}),
        }
