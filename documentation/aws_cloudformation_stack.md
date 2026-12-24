# aws_cloudformation_stack

## Summary

Create, update, and delete CloudFormation stacks from cookbook files, inline documents or HTTPS URLs.

## Shared Properties

All resources support `region`, `aws_access_key`, `aws_secret_access_key`, `aws_session_token`, `aws_assume_role_arn`, and `aws_role_session_name` through the shared AWS partial.

## Actions

- `:create`
- `:delete`

## Template selection

For `:create`, use one of the following inputs.

- `template_source` names a file in the cookbook's `files` directory.
- `template_body` supplies an inline JSON or YAML string.
- `template_url` supplies an HTTPS URL supported by [CloudFormation](https://docs.aws.amazon.com/AWSCloudFormation/latest/APIReference/API_CreateStack.html). Provide `template_sha256` with the URL.

```ruby
aws_cloudformation_stack 'reports' do
  template_url 'https://example.s3.amazonaws.com/reports-v2.yaml'
  template_sha256 node['reports']['template_sha256']
  region 'us-west-2'
end
```

Calculate the SHA-256 digest of the original template bytes when publishing
the file. Chef compares it with the deployed [original template](https://docs.aws.amazon.com/AWSCloudFormation/latest/APIReference/API_GetTemplate.html)
to skip repeat updates. CloudFormation fetches the URL directly. Chef cannot
verify the remote file before deployment. Use an immutable object URL and
update its digest alongside it. A stale digest can skip a needed update or
cause repeated update attempts.

Supply parameter hashes with symbol keys. Set `use_previous_value: true` to
retain an existing value during updates. To delete a stack, only the stack
name and normal AWS connection settings are needed.
