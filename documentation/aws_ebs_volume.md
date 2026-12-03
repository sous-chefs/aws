# aws_ebs_volume

## Summary

Create, attach, detach, snapshot, prune, and delete EBS volumes.

## Shared Properties

All resources support `region`, `aws_access_key`, `aws_secret_access_key`, `aws_session_token`, `aws_assume_role_arn`, and `aws_role_session_name` through the shared AWS partial.

## Actions

- `:create`
- `:attach`
- `:detach`
- `:delete`
- `:snapshot`
- `:prune`

## Notes

Use the resource name shown in this document as the public DSL entrypoint. For property details and examples, see the main README and the corresponding resource implementation in `resources/`.


## Modify an existing volume

Use `:modify` with `volume_id`, a volume remembered during the current run, or
the device of a locally attached volume. Explicit `size`, `volume_type`,
`piops` and `throughput` settings reconcile in place. EBS supports growth and
the action leaves partitions, filesystems and encryption configuration alone.
The existing `timeout` applies to the wait for EC2 to finish. Some AWS changes
take hours. Use a longer timeout for those changes. Later converges
can resume waiting for an active modification with the same target settings.

```ruby
aws_ebs_volume 'application data' do
  volume_id 'vol-0123456789abcdef0'
  size 100
  volume_type 'gp3'
  piops 4000
  throughput 200
  timeout 900
  action :modify
end
```

Tags on new volumes and snapshots require `ec2:CreateTags` permission for the create request.
