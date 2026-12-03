# aws_cloudwatch_log_group

Creates or deletes a CloudWatch Logs log group by name. Use `retention` to
set the number of days to keep logs or pass `:never_expire` to remove an
existing retention policy. Omit `retention` to preserve the current policy.
Set `tags` to manage the complete tag map, or leave it unset to preserve tags.

Deleting a log group also deletes its stored logs.
