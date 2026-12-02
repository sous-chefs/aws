# aws_s3_bucket

## Summary

Create, version, and delete S3 buckets.

## Shared Properties

All resources support `region`, `aws_access_key`, `aws_secret_access_key`, `aws_session_token`, `aws_assume_role_arn`, and `aws_role_session_name` through the shared AWS partial.

## Actions

- `:create`
- `:delete`

Set `versioning true` to enable versioning when creating or converging a bucket.
Set `versioning false` to suspend enabled versioning. Omitting the property
leaves the bucket's versioning setting alone.

## Notes

Use the resource name shown in this document as the public DSL entrypoint. For property details and examples, see the main README and the corresponding resource implementation in `resources/`.
