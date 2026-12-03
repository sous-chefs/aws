# aws_cloudwatch

## Summary

Manage CloudWatch alarms and alarm action state.

## Shared Properties

All resources support `region`, `aws_access_key`, `aws_secret_access_key`, `aws_session_token`, `aws_assume_role_arn`, and `aws_role_session_name` through the shared AWS partial.

## Actions

- `:create`
- `:delete`
- `:disable_action`
- `:enable_action`

## Notes

Use the resource name shown in this document as the public DSL entrypoint. For property details and examples, see the main README and the corresponding resource implementation in `resources/`.

Set `datapoints_to_alarm` to require a specific number of breaching datapoints within `evaluation_periods`.

The delete action reads the current metric alarm before deleting it. Grant `cloudwatch:DescribeAlarms` alongside `cloudwatch:DeleteAlarms` for recipes that only delete alarms.
