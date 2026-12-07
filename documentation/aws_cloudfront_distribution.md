# CloudFront distributions

`aws_cloudfront_distribution` creates and updates a distribution with `:create` and disables, waits for deployment, and deletes it with `:delete`. Keep the Chef resource name stable. The resource uses it as the basis for a deterministic CloudFront caller reference. Set `distribution_id` to manage an existing distribution explicitly, which also avoids account-wide discovery. Name-based discovery requires permission to list distributions and read their configuration. Set `return_key` to store the distribution ID in `node.run_state`.

Supply a `distribution_config` hash in [Ruby SDK format](https://docs.aws.amazon.com/sdk-for-ruby/v3/api/Aws/CloudFront/Types/DistributionConfig.html). Set all fields required by CloudFront on creation. During updates, omitted top-level settings represented by the installed SDK are preserved. Within nested settings, supplied fields detect drift. Omit optional nested fields from a changed section to let CloudFront apply defaults, or set a previously managed optional field explicitly to `nil` where CloudFront allows removal. Supply all required fields in each section. A custom hostname also needs a viewer certificate covering the alias and a DNS record pointing to the distribution.

For a custom hostname, add both settings to the distribution configuration. The ACM certificate must be in `us-east-1` and cover the alias.

```ruby
aliases: { quantity: 1, items: ['www.example.com'] },
viewer_certificate: {
  acm_certificate_arn: 'arn:aws:acm:us-east-1:123456789012:certificate/EXAMPLE',
  ssl_support_method: 'sni-only',
  minimum_protocol_version: 'TLSv1.2_2021',
},
```

The following deployment recipe assumes the public website endpoint is intentional. Configure the existing bucket policy to allow reads of the website objects and check bucket- and account-level S3 Block Public Access. Upload pages with `aws_s3_object`. Manage the deployment identity with `aws_iam_user` and grant the deployment policy via `aws_iam_group` membership.

```ruby
aws_s3_bucket 'example-public-site' do
  region 'us-west-2'
end

aws_s3_bucket_website 'example-public-site' do
  region 'us-west-2'
  website_configuration({
    index_document: { suffix: 'index.html' },
    error_document: { key: '404.html' },
  })
end

aws_cloudfront_distribution 'example-public-site' do
  distribution_config({
    comment: 'Example public site',
    enabled: true,
    default_root_object: 'index.html',
    origins: {
      quantity: 1,
      items: [{
        id: 'website',
        domain_name: 'example-public-site.s3-website-us-west-2.amazonaws.com',
        custom_origin_config: {
          http_port: 80, https_port: 443, origin_protocol_policy: 'http-only',
        },
      }],
    },
    default_cache_behavior: {
      target_origin_id: 'website',
      viewer_protocol_policy: 'redirect-to-https',
      forwarded_values: { query_string: false, cookies: { forward: 'none' } },
      min_ttl: 0,
    },
    custom_error_responses: {
      quantity: 1,
      items: [{ error_code: 404, response_page_path: '/404.html', response_code: '404' }],
    },
  })
end
```

For a private S3 origin, use the S3 REST endpoint and keep public access blocked. The cookbook's pinned CloudFront SDK supports referencing an existing origin access identity through `s3_origin_config.origin_access_identity`. Origin Access Control requires a newer CloudFront SDK than the cookbook's runtime core constraint supports. Avoid adopting a distribution that relies on configuration fields the installed SDK cannot read.
