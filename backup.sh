#!/bin/bash
set -o errexit -o nounset -o pipefail

export AWS_PAGER=""

s3() {
  aws s3 --region "$AWS_REGION" "$@"
}

# Generic s3api wrapper: only injects region, NOT bucket
s3api() {
  aws s3api --region "$AWS_REGION" "$@"
}

bucket_exists() {
  # Check we can access the bucket (no create)
  s3api head-bucket --bucket "$S3_BUCKET_NAME" 2>/dev/null
}

create_bucket() {
  echo "Bucket $S3_BUCKET_NAME doesn't exist. Creating it now..."

  # create bucket (non-us-east-1 requires LocationConstraint)
  s3api create-bucket \
    --bucket "$S3_BUCKET_NAME" \
    --create-bucket-configuration LocationConstraint="$AWS_REGION" \
    --object-ownership BucketOwnerEnforced

  # block public access
  s3api put-public-access-block \
    --bucket "$S3_BUCKET_NAME" \
    --public-access-block-configuration \
    "BlockPublicAcls=true,IgnorePublicAcls=true,BlockPublicPolicy=true,RestrictPublicBuckets=true"

  # enable versioning
  s3api put-bucket-versioning \
    --bucket "$S3_BUCKET_NAME" \
    --versioning-configuration Status=Enabled

  # encrypt objects
  s3api put-bucket-encryption \
    --bucket "$S3_BUCKET_NAME" \
    --server-side-encryption-configuration \
    '{"Rules":[{"ApplyServerSideEncryptionByDefault":{"SSEAlgorithm":"AES256"}}]}'
}

ensure_bucket_exists() {
  if bucket_exists; then
    return
  fi
  echo "Bucket $S3_BUCKET_NAME not found or access denied. Check bucket name, region, and IAM permissions."
  exit 2
}

pg_dump_database() {
  pg_dump --no-owner --no-privileges --clean --if-exists --quote-all-identifiers "$DATABASE_URL"
}

upload_to_bucket() {
  s3 cp - "s3://$S3_BUCKET_NAME/$(date +%Y/%m/%d/backup-%H-%M-%S.sql.gz)"
}

main() {
  ensure_bucket_exists
  echo "Taking backup and uploading it to S3..."
  pg_dump_database | gzip | upload_to_bucket
  echo "Done."
}

main
