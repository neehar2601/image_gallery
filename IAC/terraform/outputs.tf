output "cloudfront_url" {
  description = "Gallery website URL — open this in the browser."
  value       = "https://${aws_cloudfront_distribution.gallery.domain_name}"
}

output "cloudfront_distribution_id" {
  description = "Distribution ID — needed for cache invalidations."
  value       = aws_cloudfront_distribution.gallery.id
}

output "api_gateway_url" {
  description = "API Gateway endpoint — set this as API_URL in the frontend."
  value       = "${aws_apigatewayv2_stage.default.invoke_url}/images"
}

output "website_bucket_name" {
  description = "Upload index.html, CSS, and JS here."
  value       = aws_s3_bucket.website.id
}

output "images_bucket_name" {
  description = "Upload images under the images/ prefix here."
  value       = aws_s3_bucket.images.id
}

output "lambda_function_name" {
  description = "Lambda function name."
  value       = aws_lambda_function.gallery.function_name
}

output "deploy_website_command" {
  description = "AWS CLI command to sync website files."
  value       = "aws s3 sync ./website s3://${aws_s3_bucket.website.id}"
}

output "invalidate_cache_command" {
  description = "AWS CLI command to invalidate the CloudFront cache after deploying."
  value       = "aws cloudfront create-invalidation --distribution-id ${aws_cloudfront_distribution.gallery.id} --paths \"/*\""
}
