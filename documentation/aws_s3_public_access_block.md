# aws_s3_public_access_block

Configure the four bucket-level S3 Block Public Access settings on an existing
general-purpose bucket. All four settings default to `true`.

```ruby
aws_s3_public_access_block 'application-config' do
  region 'eu-west-2'
  action :configure
end
```

Set `bucket` to override the bucket name. The four Boolean properties are
`block_public_acls`, `ignore_public_acls`, `block_public_policy`, and
`restrict_public_buckets`. `:configure` writes only if the bucket settings
differ. Account and organisation settings can impose additional restrictions.

Grant `s3:GetBucketPublicAccessBlock` and `s3:PutBucketPublicAccessBlock` on the
bucket. See the [AWS Block Public Access guide](https://docs.aws.amazon.com/AmazonS3/latest/userguide/access-control-block-public-access.html)
for the effect of each setting.
