# aws_s3_file

## Summary

Download and manage files sourced from S3.

## Shared Properties

All resources support `region`, `aws_access_key`, `aws_secret_access_key`, `aws_session_token`, `aws_assume_role_arn`, and `aws_role_session_name` through the shared AWS partial.

## Actions

- `:create`
- `:create_if_missing`
- `:delete`
- `:touch`

Set `version_id` to download a specific object version. The AWS identity needs
`s3:GetObjectVersion` for this download. Omit `version_id` to use the current
object. The `:delete` action removes the local file.

Downloads pass a presigned URL to Chef's HTTP client. Chef's HTTP trace
logging can display that URL while it is valid.

## Notes

Use the resource name shown in this document as the public DSL entrypoint. For property details and examples, see the main README and the corresponding resource implementation in `resources/`.
