terraform {
  required_version = ">= 1.5.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
    }
  }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = merge(
      {
        Project     = var.project_name
        ManagedBy   = "Terraform"
      },
      var.tags
    )
  }
}

# ─────────────────────────────────────────────
# Locals
# ─────────────────────────────────────────────
locals {
  website_bucket_name = "${var.project_name}-website-${var.bucket_name_suffix}"
  images_bucket_name  = "${var.project_name}-images-${var.bucket_name_suffix}"
}

# ─────────────────────────────────────────────
# Data Sources
# ─────────────────────────────────────────────
data "aws_caller_identity" "current" {}

data "aws_cloudfront_cache_policy" "caching_optimized" {
  name = "Managed-CachingOptimized"
}

# Package Lambda source into a zip file
data "archive_file" "lambda_zip" {
  type        = "zip"
  source_file = "${path.module}/lambda/index.py"
  output_path = "${path.module}/lambda/function.zip"
}

# ─────────────────────────────────────────────
# S3 — Website Bucket
# ─────────────────────────────────────────────
resource "aws_s3_bucket" "website" {
  bucket        = local.website_bucket_name
  force_destroy = var.force_destroy_buckets
}

resource "aws_s3_bucket_public_access_block" "website" {
  bucket                  = aws_s3_bucket.website.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "website" {
  bucket = aws_s3_bucket.website.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# ─────────────────────────────────────────────
# S3 — Images Bucket
# ─────────────────────────────────────────────
resource "aws_s3_bucket" "images" {
  bucket        = local.images_bucket_name
  force_destroy = var.force_destroy_buckets
}

resource "aws_s3_bucket_public_access_block" "images" {
  bucket                  = aws_s3_bucket.images.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "images" {
  bucket = aws_s3_bucket.images.id
  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

# ─────────────────────────────────────────────
# CloudFront — Origin Access Controls
# ─────────────────────────────────────────────
resource "aws_cloudfront_origin_access_control" "website" {
  name                              = "${var.project_name}-website-oac-${var.bucket_name_suffix}"
  description                       = "OAC for the gallery website S3 origin"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

resource "aws_cloudfront_origin_access_control" "images" {
  name                              = "${var.project_name}-images-oac-${var.bucket_name_suffix}"
  description                       = "OAC for the gallery images S3 origin"
  origin_access_control_origin_type = "s3"
  signing_behavior                  = "always"
  signing_protocol                  = "sigv4"
}

# ─────────────────────────────────────────────
# CloudFront — Distribution
# ─────────────────────────────────────────────
resource "aws_cloudfront_distribution" "gallery" {
  comment             = "${var.project_name} Image Gallery"
  enabled             = true
  default_root_object = "index.html"
  price_class         = var.cloudfront_price_class
  http_version        = "http2"
  is_ipv6_enabled     = true

  # Origin 1 — Website files
  origin {
    origin_id                = "WebsiteS3Origin"
    domain_name              = aws_s3_bucket.website.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.website.id
  }

  # Origin 2 — Images
  origin {
    origin_id                = "ImagesS3Origin"
    domain_name              = aws_s3_bucket.images.bucket_regional_domain_name
    origin_access_control_id = aws_cloudfront_origin_access_control.images.id
  }

  # /images/* behavior — evaluated before default
  ordered_cache_behavior {
    path_pattern           = "/images/*"
    target_origin_id       = "ImagesS3Origin"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = data.aws_cloudfront_cache_policy.caching_optimized.id
    compress               = true
  }

  # Default * behavior — website files
  default_cache_behavior {
    target_origin_id       = "WebsiteS3Origin"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    cache_policy_id        = data.aws_cloudfront_cache_policy.caching_optimized.id
    compress               = true
  }

  restrictions {
    geo_restriction {
      restriction_type = "none"
    }
  }

  viewer_certificate {
    cloudfront_default_certificate = true
  }
}

# ─────────────────────────────────────────────
# S3 Bucket Policies (OAC)
# ─────────────────────────────────────────────
resource "aws_s3_bucket_policy" "website" {
  bucket = aws_s3_bucket.website.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "AllowCloudFrontReadWebsite"
      Effect = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.website.arn}/*"
      Condition = {
        StringEquals = {
          "AWS:SourceArn" = aws_cloudfront_distribution.gallery.arn
        }
      }
    }]
  })

  depends_on = [aws_s3_bucket_public_access_block.website]
}

resource "aws_s3_bucket_policy" "images" {
  bucket = aws_s3_bucket.images.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid    = "AllowCloudFrontReadImages"
      Effect = "Allow"
      Principal = { Service = "cloudfront.amazonaws.com" }
      Action    = "s3:GetObject"
      Resource  = "${aws_s3_bucket.images.arn}/*"
      Condition = {
        StringEquals = {
          "AWS:SourceArn" = aws_cloudfront_distribution.gallery.arn
        }
      }
    }]
  })

  depends_on = [aws_s3_bucket_public_access_block.images]
}

# ─────────────────────────────────────────────
# Lambda — IAM Role
# ─────────────────────────────────────────────
resource "aws_iam_role" "lambda" {
  name = "${var.project_name}-lambda-role-${var.bucket_name_suffix}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect    = "Allow"
      Principal = { Service = "lambda.amazonaws.com" }
      Action    = "sts:AssumeRole"
    }]
  })
}

resource "aws_iam_role_policy_attachment" "lambda_basic" {
  role       = aws_iam_role.lambda.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSLambdaBasicExecutionRole"
}

resource "aws_iam_role_policy" "lambda_s3_list" {
  name = "ListGalleryImages"
  role = aws_iam_role.lambda.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Sid      = "ListGalleryImages"
      Effect   = "Allow"
      Action   = "s3:ListBucket"
      Resource = aws_s3_bucket.images.arn
    }]
  })
}

# ─────────────────────────────────────────────
# Lambda — Function
# ─────────────────────────────────────────────
resource "aws_lambda_function" "gallery" {
  function_name    = "${var.project_name}-list-images-${var.bucket_name_suffix}"
  description      = "Lists images from private S3 and returns full CloudFront URLs."
  role             = aws_iam_role.lambda.arn
  runtime          = "python3.12"
  handler          = "index.lambda_handler"
  timeout          = 30
  memory_size      = 128
  filename         = data.archive_file.lambda_zip.output_path
  source_code_hash = data.archive_file.lambda_zip.output_base64sha256

  environment {
    variables = {
      BUCKET_NAME       = aws_s3_bucket.images.id
      CLOUDFRONT_DOMAIN = aws_cloudfront_distribution.gallery.domain_name
    }
  }

  depends_on = [aws_iam_role_policy_attachment.lambda_basic]
}

# ─────────────────────────────────────────────
# API Gateway — HTTP API
# ─────────────────────────────────────────────
resource "aws_apigatewayv2_api" "gallery" {
  name          = "${var.project_name}-api-${var.bucket_name_suffix}"
  description   = "HTTP API for listing gallery images via Lambda"
  protocol_type = "HTTP"

  cors_configuration {
    allow_origins = ["https://${aws_cloudfront_distribution.gallery.domain_name}"]
    allow_methods = ["GET", "OPTIONS"]
    allow_headers = ["Content-Type"]
    max_age       = 300
  }
}

resource "aws_apigatewayv2_integration" "lambda" {
  api_id                 = aws_apigatewayv2_api.gallery.id
  integration_type       = "AWS_PROXY"
  integration_uri        = aws_lambda_function.gallery.invoke_arn
  payload_format_version = "2.0"
  timeout_milliseconds   = 29000
}

resource "aws_apigatewayv2_route" "images" {
  api_id    = aws_apigatewayv2_api.gallery.id
  route_key = "GET /images"
  target    = "integrations/${aws_apigatewayv2_integration.lambda.id}"
}

resource "aws_apigatewayv2_stage" "default" {
  api_id      = aws_apigatewayv2_api.gallery.id
  name        = "$default"
  auto_deploy = true
}

resource "aws_lambda_permission" "apigw" {
  statement_id  = "AllowAPIGatewayInvoke"
  action        = "lambda:InvokeFunction"
  function_name = aws_lambda_function.gallery.function_name
  principal     = "apigateway.amazonaws.com"
  source_arn    = "${aws_apigatewayv2_api.gallery.execution_arn}/*/*/images"
}
