# S3 bucket website configuration

`aws_s3_bucket_website` manages the website configuration on an existing S3 bucket. Use the default `:configure` action to set the complete configuration, or `:delete` to remove it. The configuration uses the [Ruby SDK field names](https://docs.aws.amazon.com/sdk-for-ruby/v3/api/Aws/S3/Types/WebsiteConfiguration.html), including index and error documents, routing rules, and whole-site redirects.

```ruby
aws_s3_bucket_website 'example-site' do
  region 'eu-west-2'
  website_configuration({
    index_document: { suffix: 'index.html' },
    error_document: { key: '404.html' },
  })
end
```

Manage access separately with `aws_s3_bucket_policy` and `aws_s3_public_access_block`. S3 website endpoints use HTTP and require public access to serve content. A private bucket behind CloudFront uses the S3 REST endpoint and CloudFront Origin Access Control.
