# aws_s3_object

Upload a local file to one key in a general-purpose S3 bucket with `:put`.

```ruby
aws_s3_object 'nodes/web-01/config.json' do
  bucket 'application-config'
  source '/etc/myapp/config.json'
  region 'eu-west-2'
  kms_key_arn 'arn:aws:kms:eu-west-2:123456789012:key/12345678-1234-1234-1234-123456789012'
  action :put
end
```

| Property | Description |
| --- | --- |
| `key` | Exact S3 object key. Defaults to the resource name. |
| `bucket` | Existing bucket. Required. |
| `source` | Local file path. Required. The file must exist when this resource converges. |
| `kms_key_arn` | Optional KMS key ARN for SSE-KMS. When omitted, uploads use the bucket's default encryption. |
| `region` | AWS region, using the cookbook's common region and credential settings. |

The resource stores the local SHA-256 in the object's `sous-chefs-sha256`
metadata. A later converge skips the upload when that checksum and any explicit
KMS key match. An existing object without this metadata is uploaded once. Use a
single writer for each managed key. Each upload uses a single `PutObject` request.

Grant `s3:GetObject` for the metadata check and `s3:PutObject` for the upload.
Grant `s3:ListBucket` so S3 can return `404` for a missing key. Without that
permission S3 may return `403`, which fails the converge. SSE-KMS also requires
the applicable KMS permissions. See the [HeadObject](https://docs.aws.amazon.com/AmazonS3/latest/API/API_HeadObject.html)
and [PutObject](https://docs.aws.amazon.com/AmazonS3/latest/API/API_PutObject.html)
permission details.

Use `:delete` without `source` to remove the current object at the exact bucket
and key. On a versioning-enabled bucket this adds a delete marker when the
current object is present. A missing current object is already converged.

Set `version_id` with `:delete` to permanently delete that exact version or
delete marker. Deleting a current delete marker can make an older version
visible again. Current-object deletion uses `s3:GetObject`, `s3:ListBucket`
for missing-key detection, and `s3:DeleteObject`. Specific-version deletion uses
`s3:ListBucketVersions` and `s3:DeleteObjectVersion`.
