# Dynamic Image Gallery on AWS

A serverless image gallery using:

- Amazon S3 for website files and image storage
- Amazon CloudFront for HTTPS delivery and caching
- CloudFront Origin Access Control (OAC) for private S3 access
- AWS Lambda for dynamically listing image objects
- Amazon API Gateway for exposing the Lambda endpoint
- HTML, CSS, and JavaScript for the frontend

The gallery allows users to select a main folder and batch/subfolder, search image paths, and view images dynamically without hardcoding image URLs.

## 1. Architecture

```text
User Browser
    |
    | GET website and images
    v
CloudFront Distribution
    |
    |-- Default behavior (*) ------> Website S3 bucket
    |                                  index.html, CSS, JavaScript
    |
    |-- /images/* ------------------> Images S3 bucket
                                       Private image objects

User Browser
    |
    | GET /images
    v
API Gateway
    |
    v
Lambda
    |
    | s3:ListBucket
    v
Private Images S3 bucket
```

Lambda returns CloudFront URLs, for example:

```text
https://dj209obmn76yt.cloudfront.net/images/24-25/2026-08-05/OCI.jpeg
```

The browser uses these CloudFront URLs to load the private images.

## 2. Important Architecture Note

For a private S3 bucket, configure CloudFront with a normal **S3 bucket origin** and Origin Access Control. Do not use the S3 website endpoint as the CloudFront origin because OAC is intended for an S3 origin, not the S3 website endpoint.

The CloudFront distribution can still serve `index.html` as the default root object. In this design, CloudFront performs the website delivery, while S3 stores the files.

If you specifically use the S3 website endpoint as the origin, the bucket generally needs public read access. That is not the recommended configuration for this private-bucket design.

## 3. S3 Buckets

This guide uses two buckets for clearer separation:

```text
college-gallery-website
college-gallery-images
```

You can also use one bucket, but two buckets make it easier to apply different permissions and lifecycle rules.

### Website bucket structure

```text
college-gallery-website/
├── index.html
├── css/
│   └── styles.css
└── js/
    └── gallery.js
```

### Images bucket structure

```text
college-gallery-images/
└── images/
    ├── 23-24/
    │   └── test_day/
    │       └── 20250411_203641.jpg
    ├── 24-25/
    │   ├── 2026-08-05/
    │   │   ├── NSG_deployment.png
    │   │   └── OCI.jpeg
    │   └── 2026-08-06/
    │       ├── Cafe_web_azure.png
    │       └── Cafe_web_terminal.png
    └── Upanayana/
        └── Neehar/
            └── ACI_group_FQDN.png
```

S3 does not require real folders. The folder structure is represented by prefixes in object keys.

## 4. Create the S3 Buckets

1. Open the Amazon S3 console.
2. Create the website bucket.
3. Create the images bucket.
4. Keep **Block all public access** enabled for both buckets.
5. Keep Object Ownership as **Bucket owner enforced**.
6. Upload the website files to the website bucket.
7. Upload images under the `images/` prefix in the image bucket.

Do not add a public-read bucket policy.

## 5. CloudFront Distribution

Create one CloudFront distribution with two origins.

### 5.1 Add the website origin

1. Open CloudFront.
2. Create a distribution or edit an existing distribution.
3. Add the website S3 bucket as an origin.
4. Select the S3 bucket origin, not the website endpoint.
5. Create or select an Origin Access Control.
6. Set signing behavior to **Sign requests**.
7. Name the origin:

```text
WebsiteS3Origin
```

### 5.2 Add the images origin

1. Open the distribution's **Origins** tab.
2. Choose **Create origin**.
3. Select the images S3 bucket.
4. Use an S3 origin.
5. Attach an OAC.
6. Set signing behavior to **Sign requests**.
7. Name the origin:

```text
ImagesS3Origin
```

### 5.3 Configure the default behavior

Edit the default cache behavior:

```text
Path pattern: Default (*)
Origin: WebsiteS3Origin
Viewer protocol policy: Redirect HTTP to HTTPS
Allowed methods: GET, HEAD
Cache policy: CachingOptimized
```

### 5.4 Configure the image behavior

Create another cache behavior:

```text
Path pattern: /images/*
Origin: ImagesS3Origin
Viewer protocol policy: Redirect HTTP to HTTPS
Allowed methods: GET, HEAD
Cache policy: CachingOptimized
```

The `/images/*` behavior must route image requests to the image origin.

### 5.5 Configure the default root object

Set the CloudFront default root object to:

```text
index.html
```

The routing will be:

```text
/                         -> WebsiteS3Origin
/index.html               -> WebsiteS3Origin
/js/gallery.js            -> WebsiteS3Origin
/images/*                 -> ImagesS3Origin
```

## 6. Website S3 Bucket Policy

After creating the CloudFront distribution and OAC, add this policy to the website bucket.

Replace:

- `college-gallery-website`
- `AWS_ACCOUNT_ID`
- `CLOUDFRONT_DISTRIBUTION_ID`

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowCloudFrontReadWebsite",
      "Effect": "Allow",
      "Principal": {
        "Service": "cloudfront.amazonaws.com"
      },
      "Action": "s3:GetObject",
      "Resource": "arn:aws:s3:::college-gallery-website/*",
      "Condition": {
        "StringEquals": {
          "AWS:SourceArn": "arn:aws:cloudfront::AWS_ACCOUNT_ID:distribution/CLOUDFRONT_DISTRIBUTION_ID"
        }
      }
    }
  ]
}
```

This allows only the selected CloudFront distribution to read website objects.

## 7. Images S3 Bucket Policy

Add this policy to the images bucket.

Replace:

- `college-gallery-images`
- `AWS_ACCOUNT_ID`
- `CLOUDFRONT_DISTRIBUTION_ID`

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "AllowCloudFrontReadImages",
      "Effect": "Allow",
      "Principal": {
        "Service": "cloudfront.amazonaws.com"
      },
      "Action": "s3:GetObject",
      "Resource": "arn:aws:s3:::college-gallery-images/images/*",
      "Condition": {
        "StringEquals": {
          "AWS:SourceArn": "arn:aws:cloudfront::AWS_ACCOUNT_ID:distribution/CLOUDFRONT_DISTRIBUTION_ID"
        }
      }
    }
  ]
}
```

The policy grants CloudFront read access to image objects but does not make them public.

## 8. Lambda IAM Role

Create a Lambda execution role with:

- `AWSLambdaBasicExecutionRole` for CloudWatch logging
- The following inline policy for S3 listing

### Lambda S3 list policy

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "ListGalleryImages",
      "Effect": "Allow",
      "Action": "s3:ListBucket",
      "Resource": "arn:aws:s3:::college-gallery-images",
      "Condition": {
        "StringLike": {
          "s3:prefix": [
            "images/*"
          ]
        }
      }
    }
  ]
}
```

The Lambda function only lists objects. It does not need public access and does not need `s3:PutObject` or `s3:DeleteObject`.

If your Lambda must read object metadata or validate objects, add this separate permission:

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "ReadGalleryObjects",
      "Effect": "Allow",
      "Action": "s3:GetObject",
      "Resource": "arn:aws:s3:::college-gallery-images/images/*"
    }
  ]
}
```

## 9. Lambda Environment Variables

Configure these Lambda environment variables:

```text
BUCKET_NAME=college-gallery-images
CLOUDFRONT_DOMAIN=dj209obmn76yt.cloudfront.net
```

Do not include `https://` in `CLOUDFRONT_DOMAIN`.

## 10. Lambda Function

Create a Python Lambda function and use the following code:

```python
import boto3
import os
import json
from urllib.parse import quote

s3 = boto3.client("s3")

BUCKET_NAME = os.environ["BUCKET_NAME"]
CLOUDFRONT_DOMAIN = os.environ["CLOUDFRONT_DOMAIN"]

ALLOWED_EXTENSIONS = (
    ".jpg",
    ".jpeg",
    ".png",
    ".gif",
    ".webp"
)


def lambda_handler(event, context):
    query_params = event.get("queryStringParameters") or {}

    # Optional server-side prefix filter.
    # Example: ?prefix=images/24-25/
    requested_prefix = query_params.get("prefix", "").strip()

    if requested_prefix:
        prefix = requested_prefix
        if not prefix.endswith("/"):
            prefix += "/"
    else:
        prefix = ""

    paginator = s3.get_paginator("list_objects_v2")
    images = []

    try:
        for page in paginator.paginate(
            Bucket=BUCKET_NAME,
            Prefix=prefix
        ):
            for obj in page.get("Contents", []):
                key = obj["Key"]

                if key.lower().endswith(ALLOWED_EXTENSIONS):
                    encoded_key = quote(key, safe="/")
                    cloudfront_url = (
                        f"https://{CLOUDFRONT_DOMAIN}/{encoded_key}"
                    )

                    images.append({
                        "key": key,
                        "url": cloudfront_url
                    })

        return {
            "statusCode": 200,
            "headers": {
                "Content-Type": "application/json",
                "Access-Control-Allow-Origin": "*",
                "Cache-Control": "no-store"
            },
            "body": json.dumps({"images": images})
        }

    except Exception as error:
        print(f"Error while listing objects: {error}")

        return {
            "statusCode": 500,
            "headers": {
                "Content-Type": "application/json",
                "Access-Control-Allow-Origin": "*"
            },
            "body": json.dumps({
                "error": "Unable to list gallery images"
            })
        }
```

### Lambda behavior

The function:

1. Lists objects in the image bucket.
2. Filters image extensions.
3. Supports an optional `prefix` query parameter.
4. Encodes special characters in object keys.
5. Builds CloudFront URLs.
6. Returns the image key and URL as JSON.

Example request:

```text
GET /images?prefix=images/24-25/
```

Example response:

```json
{
  "images": [
    {
      "key": "images/24-25/2026-08-05/OCI.jpeg",
      "url": "https://dj209obmn76yt.cloudfront.net/images/24-25/2026-08-05/OCI.jpeg"
    }
  ]
}
```

## 11. API Gateway

Create an HTTP API in API Gateway.

### Route

```text
GET /images
```

### Integration

Connect the route to the Lambda function.

### CORS

For testing, configure:

```text
Allowed origins: *
Allowed methods: GET, OPTIONS
Allowed headers: Content-Type
```

For production, replace `*` with your CloudFront domain:

```text
https://dj209obmn76yt.cloudfront.net
```

If you use a custom domain, use that domain instead.

### Example API requests

List all images:

```text
https://YOUR_API_ID.execute-api.YOUR_REGION.amazonaws.com/images
```

List only one batch:

```text
https://YOUR_API_ID.execute-api.YOUR_REGION.amazonaws.com/images?prefix=images/24-25/
```

## 12. Frontend `index.html`

Upload the generated `index.html` file to the website bucket.

Before uploading, update this line in the file:

```javascript
const API_URL = "YOUR_API_GATEWAY_ENDPOINT/images";
```

Example:

```javascript
const API_URL =
  "https://abc123.execute-api.ap-south-1.amazonaws.com/images";
```

The frontend uses the returned object key to derive:

```text
Main folder: images
Batch: 24-25
Remaining path: 2026-08-05/OCI.jpeg
```

The frontend provides:

- Main folder dropdown
- Batch/subfolder dropdown
- Text search
- Dynamic image rendering
- Responsive layout
- Image lightbox
- Hero slideshow

The image URLs are not hardcoded into HTML. They are received at runtime from Lambda through API Gateway.

## 13. Deploy Website Files

Using the AWS CLI:

```bash
aws s3 sync ./website s3://college-gallery-website
```

Example project structure:

```text
project/
├── website/
│   └── index.html
└── README.md
```

Upload only the website files to the website bucket. Upload images to the images bucket.

## 14. CloudFront Cache Invalidation

After updating `index.html` or JavaScript files, create an invalidation:

```bash
aws cloudfront create-invalidation \
  --distribution-id CLOUDFRONT_DISTRIBUTION_ID \
  --paths "/*"
```

For image uploads, an invalidation is usually not required when each new image has a unique object key. CloudFront will request the new object when the new URL is first used.

## 15. Testing

### Test the CloudFront website

```text
https://dj209obmn76yt.cloudfront.net/
```

Expected result: `index.html` loads.

### Test a website asset

```text
https://dj209obmn76yt.cloudfront.net/js/gallery.js
```

Expected result: the JavaScript file loads.

### Test the API

```text
https://YOUR_API_ID.execute-api.YOUR_REGION.amazonaws.com/images
```

Expected result:

```json
{
  "images": []
}
```

or an array of image objects.

### Test an image through CloudFront

```text
https://dj209obmn76yt.cloudfront.net/images/24-25/2026-08-05/OCI.jpeg
```

Expected result: the image loads.

### Test direct S3 access

```text
https://college-gallery-images.s3.amazonaws.com/images/24-25/2026-08-05/OCI.jpeg
```

Expected result: `AccessDenied`.

This confirms that the image is not publicly accessible and is being delivered through CloudFront.

## 16. Troubleshooting

### Website returns `AccessDenied`

Check:

- CloudFront OAC is attached to the website origin.
- Website bucket policy contains the correct distribution ARN.
- `index.html` exists at the bucket root.
- CloudFront default root object is `index.html`.
- The CloudFront origin uses the S3 bucket origin, not the website endpoint.

### Images return `AccessDenied`

Check:

- `/images/*` behavior exists.
- `/images/*` behavior points to `ImagesS3Origin`.
- Images bucket policy contains the correct CloudFront distribution ARN.
- OAC is attached to the images origin.
- The image URL contains the correct object key.

### API request fails in the browser

Check:

- API Gateway CORS configuration.
- Lambda response includes `Access-Control-Allow-Origin`.
- API URL is correct.
- API Gateway route is deployed.
- Browser developer tools for the exact error.

### Lambda returns no images

Check:

- `BUCKET_NAME` is correct.
- Lambda role has `s3:ListBucket`.
- Object keys start with the expected prefix.
- Images use an allowed extension.
- Lambda CloudWatch logs for errors.

### New images do not appear

Check:

- The image was uploaded to the expected bucket and prefix.
- The API response contains the new object.
- The frontend has been reloaded.
- Browser cache is not displaying an old response.
- `Cache-Control: no-store` is present for the API during testing.

## 17. Security Checklist

- Keep S3 Block Public Access enabled.
- Do not use a public-read bucket policy.
- Use CloudFront OAC instead of public S3 access.
- Restrict Lambda permissions to the required bucket and prefix.
- Do not grant Lambda `s3:DeleteObject` or `s3:PutObject` unless required.
- Replace API Gateway CORS `*` with the exact CloudFront domain in production.
- Consider API throttling for a public API.
- Enable CloudWatch logs and alarms.
- Add pagination if the gallery becomes large.
- Use signed CloudFront URLs or cookies if the gallery should not be publicly viewable.

## 18. Final Flow

```text
1. User opens CloudFront URL.
2. CloudFront returns index.html from the private website bucket.
3. JavaScript calls API Gateway.
4. API Gateway invokes Lambda.
5. Lambda lists image keys from the private images bucket.
6. Lambda builds CloudFront URLs.
7. API Gateway returns image metadata.
8. JavaScript filters images by folder and batch.
9. Browser loads images from CloudFront.
10. CloudFront retrieves uncached images from S3 using OAC.
```

## 19. Cleanup

To remove the resources:

1. Delete CloudFront distribution.
2. Delete API Gateway API.
3. Delete Lambda function.
4. Delete Lambda IAM role.
5. Empty and delete the S3 buckets.
6. Remove CloudWatch log groups if no longer required.

Be careful: deleting an S3 bucket requires the bucket to be empty first.
