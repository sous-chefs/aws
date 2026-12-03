# aws_s3_bucket_encryption

Configure default encryption for new uploads to an existing general-purpose
S3 bucket. Select `AES256` for SSE-S3 or `aws:kms` for SSE-KMS. For SSE-KMS,
omit `kms_key_arn` to use the AWS-managed S3 key or provide the full ARN of a
customer-managed key. `bucket_key_enabled` defaults to `false` and can be
enabled with SSE-KMS.

```ruby
aws_s3_bucket_encryption 'application-config' do
  region 'eu-west-2'
  algorithm 'aws:kms'
  kms_key_arn 'arn:aws:kms:eu-west-2:123456789012:key/12345678-1234-1234-1234-123456789012'
  bucket_key_enabled true
  action :configure
end
```

The resource replaces the bucket's default encryption configuration when the
settings differ. Existing objects retain their encryption. The Chef identity
needs `s3:GetEncryptionConfiguration` and `s3:PutEncryptionConfiguration`.
Clients that read or write SSE-KMS objects need the corresponding KMS permissions.
