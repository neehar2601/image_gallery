# IAC — Infrastructure as Code

CloudFormation and Terraform templates to provision the Dynamic Image Gallery architecture.

## Directory Structure

```
IAC/
├── cloudformation/
│   └── gallery-stack.yaml      # Single CloudFormation template
└── terraform/
    ├── main.tf                 # All resources
    ├── variables.tf            # Input variables
    ├── outputs.tf              # Output values
    └── lambda/
        └── index.py            # Lambda source (packaged by Terraform)
```

---

## Resources Provisioned

| Resource | Description |
|----------|-------------|
| `S3 (website)` | Hosts `index.html`, CSS, JS — fully private |
| `S3 (images)` | Stores images under `images/` prefix — fully private |
| `CloudFront OAC × 2` | Signs requests from CloudFront to each private S3 origin |
| `CloudFront Distribution` | Two behaviors: `/images/*` → images bucket, `*` → website bucket |
| `S3 Bucket Policies` | Allow only the specific CloudFront distribution via OAC |
| `Lambda (Python 3.12)` | Lists image objects; returns full CloudFront URLs |
| `IAM Role` | Lambda execution role with `s3:ListBucket` only |
| `API Gateway HTTP API` | `GET /images` route → Lambda, CORS locked to CloudFront domain |

---

## CloudFormation

### Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| `ProjectName` | `college-gallery` | Lowercase prefix for all resource names |
| `BucketNameSuffix` | *(required)* | Unique suffix for S3 bucket names — use your account ID or any short unique string |
| `CloudFrontPriceClass` | `PriceClass_100` | `PriceClass_100` / `PriceClass_200` / `PriceClass_All` |

### Deploy

```bash
aws cloudformation deploy \
  --template-file cloudformation/gallery-stack.yaml \
  --stack-name college-gallery \
  --parameter-overrides \
      ProjectName=college-gallery \
      BucketNameSuffix=826021122371 \
      CloudFrontPriceClass=PriceClass_100 \
  --capabilities CAPABILITY_NAMED_IAM \
  --region ap-south-1
```

### View Outputs

```bash
aws cloudformation describe-stacks \
  --stack-name college-gallery \
  --query "Stacks[0].Outputs" \
  --output table
```

### Destroy

```bash
# Empty buckets first, then delete the stack
aws s3 rm s3://college-gallery-website-<suffix> --recursive
aws s3 rm s3://college-gallery-images-<suffix> --recursive
aws cloudformation delete-stack --stack-name college-gallery
```

---

## Terraform

### Variables

| Variable | Default | Description |
|----------|---------|-------------|
| `aws_region` | `ap-south-1` | AWS region |
| `project_name` | `college-gallery` | Lowercase prefix for all resource names |
| `bucket_name_suffix` | *(required)* | Unique suffix for S3 bucket names |
| `cloudfront_price_class` | `PriceClass_100` | `PriceClass_100` / `PriceClass_200` / `PriceClass_All` |
| `force_destroy_buckets` | `false` | Allow non-empty bucket deletion (set `true` for dev teardown) |
| `tags` | `{}` | Additional tags for all resources |

### Deploy

```bash
cd terraform

terraform init

terraform apply \
  -var="bucket_name_suffix=826021122371" \
  -var="cloudfront_price_class=PriceClass_100"
```

Or create a `terraform.tfvars` file:

```hcl
aws_region             = "ap-south-1"
project_name           = "college-gallery"
bucket_name_suffix     = "826021122371"
cloudfront_price_class = "PriceClass_100"
force_destroy_buckets  = false
tags = {
  Environment = "production"
  Owner       = "neehar"
}
```

Then run:

```bash
terraform apply
```

### View Outputs

```bash
terraform output
```

### Destroy

```bash
# If force_destroy_buckets = false, empty buckets first
aws s3 rm s3://college-gallery-website-<suffix> --recursive
aws s3 rm s3://college-gallery-images-<suffix> --recursive

terraform destroy
```

If `force_destroy_buckets = true`, `terraform destroy` handles bucket emptying automatically.

---

## After Deployment

1. **Upload website files:**
   ```bash
   aws s3 sync ./website s3://college-gallery-website-<suffix>
   ```

2. **Upload images** under the `images/` prefix:
   ```bash
   aws s3 sync ./images s3://college-gallery-images-<suffix>/images/
   ```

3. **Set `API_URL`** in `index.html` or `gallery.js` to the API Gateway URL from the outputs.

4. **Invalidate cache** after updating website files:
   ```bash
   aws cloudfront create-invalidation \
     --distribution-id <DISTRIBUTION_ID> \
     --paths "/*"
   ```

---

## CloudFront Price Class Reference

| Option | Edge Locations | Best For |
|--------|----------------|----------|
| `PriceClass_100` | US, Canada, Europe | Cost-sensitive deployments |
| `PriceClass_200` | + Asia, Middle East, Africa (incl. India) | Recommended for `ap-south-1` |
| `PriceClass_All` | All global edge locations | Lowest latency worldwide |

> **AWS Free Tier — important note:**  
> CloudFront includes **1 TB data transfer out** and **10 million HTTP/HTTPS requests per month**
> free for 12 months on new AWS accounts. This benefit is applied automatically at the account level
> and is **not a price class option** — you cannot select it in CloudFormation or Terraform.
> It applies regardless of which price class you choose.
