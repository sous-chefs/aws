# aws_resource_tag

## Summary

Create, update, and remove AWS resource tags.

## Shared Properties

All resources support `region`, `aws_access_key`, `aws_secret_access_key`, `aws_session_token`, `aws_assume_role_arn`, and `aws_role_session_name` through the shared AWS partial.

## Actions

- `:update` (default) adds missing keys and changes only values that differ.
- `:add` preserves existing values.
- `:remove` requires both key and value to match.
- `:force_remove` removes matching keys regardless of value.

Pass a single instance, snapshot or volume ID as the name or set `resource_id`
to one ID or an array. Each distinct target is compared separately across all
pages of DescribeTags. The resource skips reserved `aws:` keys and leaves
unlisted tags unchanged. Updates on multiple targets are separate operations.

```ruby
aws_resource_tag 'test fleet' do
  resource_id %w(i-123456789abcdef01 vol-1234abcd)
  tags('Environment' => 'test')
  action :add
end
```
