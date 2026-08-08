variable "aws_region" {
  description = "AWS region to deploy all resources."
  type        = string
  default     = "ap-south-1"
}

variable "project_name" {
  description = "Lowercase prefix used in every resource name (e.g. 'college-gallery')."
  type        = string
  default     = "college-gallery"

  validation {
    condition     = can(regex("^[a-z0-9-]+$", var.project_name))
    error_message = "project_name must contain only lowercase letters, numbers, and hyphens."
  }
}

variable "bucket_name_suffix" {
  description = <<-EOT
    Unique suffix appended to both S3 bucket names to guarantee global uniqueness.
    Use your AWS account ID, a short random string, or any lowercase alphanumeric value.
    Example: "826021122371" or "abc123"
  EOT
  type        = string

  validation {
    condition     = can(regex("^[a-z0-9-]{3,24}$", var.bucket_name_suffix))
    error_message = "bucket_name_suffix must be 3–24 lowercase letters, numbers, or hyphens."
  }
}

variable "cloudfront_price_class" {
  description = <<-EOT
    Controls which edge locations serve your content.

    PriceClass_100 : US, Canada, Europe only                     (cheapest)
    PriceClass_200 : US, Canada, Europe, Asia, Middle East, Africa
                     Includes Indian edge nodes (recommended for ap-south-1)
    PriceClass_All : All edge locations worldwide                 (best performance)

    NOTE — AWS Free Tier:
    CloudFront gives you 1 TB data transfer out + 10 million requests/month free
    for 12 months on new accounts. This is an automatic account-level benefit that
    applies regardless of which price class you choose. It is not a variable value.
  EOT
  type        = string
  default     = "PriceClass_100"

  validation {
    condition     = contains(["PriceClass_100", "PriceClass_200", "PriceClass_All"], var.cloudfront_price_class)
    error_message = "Must be one of: PriceClass_100, PriceClass_200, PriceClass_All."
  }
}

variable "force_destroy_buckets" {
  description = "If true, S3 buckets are destroyed even when they contain objects. Set false for production."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Additional tags applied to every resource."
  type        = map(string)
  default     = {}
}
