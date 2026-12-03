# AWS agent implementation notes

This is an incremental extension. Existing AWS API resources, their SDK pins and
the legacy EC2 Kitchen suites remain supported independently of host agents.

* Host agents use vendor DEB/RPM packages and systemd. Package architecture is
  explicitly checked: x86-64 and ARM64 only. Vendor OS support still applies.
* Install requires an explicit vendor release and SHA-256 checksum. Package
  metadata supplies the installed version, including vendor revision suffixes.
* ChefSpec loads only this cookbook and its fixture cookbook. Do not scan the
  parent directory or resolve Berkshelf dependencies for unit tests.
* CloudWatch's control script translates JSON to TOML/YAML. `fetch-config`
  without `-s` does not stop/start the service, but deletes the canonical input
  JSON. Keep the cookbook's input at a separate path.
* SSM Snap and DEB installations must never coexist. Reject Snap before mutation.
* No test may enrol an SSM managed node. Only the explicitly opted-in CloudWatch acceptance test may publish metrics to its verified test account.
* The SSM download bucket can lag GitHub releases. CloudWatch download paths use
  the full `CWAGENT_VERSION`, including the build suffix, not the Git tag.
* `onPremise` CloudWatch translation requires the configured local credential
  profile even for file input. The isolated fixture uses dummy credentials.
* SSM uninstall retains `/var/lib/amazon/ssm` deliberately: registration/session
  state belongs to the managed node's decommissioning procedure.
* The Gemfile selects a compatible Chef 18 test runtime independently of legacy
  metadata SDK constraints. Run `bundle exec rspec` and `bundle exec cookstyle`
  on Ruby 3.2, plus the Cinc Workstation agent integration suite.
  Updating the runtime API-resource SDK pins remains separate work.

Vendor references:

* <https://docs.aws.amazon.com/AmazonCloudWatch/latest/monitoring/download-CloudWatch-Agent-on-EC2-Instance-commandline-first.html>
* <https://github.com/aws/amazon-cloudwatch-agent/blob/main/packaging/dependencies/amazon-cloudwatch-agent-ctl>
* <https://docs.aws.amazon.com/systems-manager/latest/userguide/manually-install-ssm-agent-linux.html>
* <https://docs.aws.amazon.com/systems-manager/latest/userguide/agent-install-ubuntu-64-snap.html>
