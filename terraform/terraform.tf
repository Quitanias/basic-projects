# S3 bucket used to exercise the AWS provider against LocalStack.
#
# Hardened to the repository's security baseline: this bucket is not a
# production resource, but leaving it wide open is exactly the habit that
# leaks into production code. See .checkov.yaml for the checks that are
# deliberately skipped and why.
resource "aws_s3_bucket" "test_bucket" {
  bucket = "tf-localstack-test-bucket"

  tags = local.tags
}

resource "aws_s3_bucket_versioning" "test_bucket" {
  bucket = aws_s3_bucket.test_bucket.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "test_bucket" {
  bucket = aws_s3_bucket.test_bucket.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "test_bucket" {
  bucket = aws_s3_bucket.test_bucket.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}
