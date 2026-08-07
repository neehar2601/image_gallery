# S3 Private Migration — Steps

Migrate from a public single-bucket setup to the private dual-bucket CloudFront OAC architecture.

---

## Phase 1 — S3 Hardening

1. Go to **S3 → each bucket → Permissions**.
2. Enable **Block all public access** on both `college-gallery-website` and `college-gallery-images`.
3. Set **Object Ownership** to **Bucket owner enforced** on both.
4. Disable **Static Website Hosting** on both buckets.
5. Remove any existing public-read bucket policy.

---

## Phase 2 — CloudFront Origins & Behaviors

1. Open the CloudFront distribution.
2. Add `college-gallery-website` as **WebsiteS3Origin** (S3 origin, not website endpoint).
   - Attach an OAC. Set signing to **Sign requests**.
3. Add `college-gallery-images` as **ImagesS3Origin** (S3 origin, not website endpoint).
   - Attach an OAC. Set signing to **Sign requests**.
4. Edit the **default (`*`) behavior** → set origin to `WebsiteS3Origin`.
5. Create an **`/images/*` behavior** → set origin to `ImagesS3Origin`.
   - Ensure `/images/*` has **higher priority** than the default.
6. Set **Viewer protocol policy** to `Redirect HTTP to HTTPS` on both behaviors.
7. Set **Default root object** to `index.html`.

---

## Phase 3 — Bucket Policies

After CloudFront generates the OAC, copy the distribution ARN and apply the bucket policies from the [README §6 and §7](./README.md).

Replace `AWS_ACCOUNT_ID` and `CLOUDFRONT_DISTRIBUTION_ID` in each policy before saving.

---

## Phase 4 — Lambda Update

1. Add environment variables to the Lambda function:
   ```
   BUCKET_NAME=college-gallery-images
   CLOUDFRONT_DOMAIN=dj209obmn76yt.cloudfront.net
   ```
2. Replace the function code with the version in [README §10](./README.md).
   - Lambda must return full CloudFront URLs, not raw S3 keys.
3. Update the Lambda IAM role inline policy to match [README §8](./README.md).
   - Only `s3:ListBucket` is required.

---

## Phase 5 — API Gateway

1. Keep the existing HTTP API and `GET /images` route.
2. Update CORS **Allowed origins** from `*` to:
   ```
   https://dj209obmn76yt.cloudfront.net
   ```
3. Remove API Gateway as a CloudFront origin/behavior if it was previously configured that way.
   - The frontend now calls the API Gateway URL directly.

---

## Phase 6 — Frontend

1. Update `API_URL` in `gallery.js` (or `index.html`) to the full API Gateway URL:
   ```javascript
   const API_URL = "https://YOUR_API_ID.execute-api.ap-south-1.amazonaws.com/images";
   ```
2. Update image rendering to use the `url` field returned by Lambda directly:
   ```javascript
   img.src = image.url; // Full CloudFront URL — no construction needed
   ```
3. Upload updated files to `college-gallery-website`.

---

## Phase 7 — Cache Invalidation

```bash
aws cloudfront create-invalidation \
  --distribution-id CLOUDFRONT_DISTRIBUTION_ID \
  --paths "/*"
```

---

## Phase 8 — Verify

| Test | Expected Result |
|------|-----------------|
| `https://dj209obmn76yt.cloudfront.net/` | `index.html` loads |
| `https://dj209obmn76yt.cloudfront.net/images/24-25/.../photo.jpg` | Image loads |
| `https://college-gallery-images.s3.amazonaws.com/images/.../photo.jpg` | `AccessDenied` |
| `GET https://YOUR_API.execute-api.../images` | JSON with `key` + `url` fields |

See [README §15](./README.md) for full testing and [README §16](./README.md) for troubleshooting.
