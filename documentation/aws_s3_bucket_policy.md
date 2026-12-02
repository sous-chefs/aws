# aws_s3_bucket_policy

Manage the complete policy document for an existing general-purpose S3 bucket.
Supply a Ruby Hash or a JSON object string. Formatting and JSON object key
order do not trigger a write. Use one owner for the complete policy.

```ruby
aws_s3_bucket_policy 'application-config' do
  region 'eu-west-2'
  policy lazy { ::File.read('/etc/myapp/bucket-policy.json') }
  action :configure
end
```

Use `:delete` without a policy to remove the bucket policy. The AWS identity
needs `s3:GetBucketPolicy` and either `s3:PutBucketPolicy` or
`s3:DeleteBucketPolicy`. S3 Block Public Access settings still apply.
