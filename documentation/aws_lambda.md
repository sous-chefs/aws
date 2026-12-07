# Lambda

The cookbook can deploy ZIP-based functions, publish versions, point an alias
at a version, and invoke the alias during Chef converge.

- `aws_lambda_layer` publishes a local ZIP and reuses a version with the same
  checksum and compatible runtimes. Set `return_key` to make the version ARN
  available in `node.run_state`. Delete an explicit `version_number`.
- `aws_lambda_function` manages a function from a local ZIP with an existing
  execution role. Use `:publish` to get an immutable version in run state.
  Version reuse compares settings exposed by the installed SDK. If external
  tooling changes newer configuration fields, publish through that tooling.
  The `:delete` action deletes the function, including its published versions.
- `aws_lambda_alias` points a named alias at one numbered version.
- `aws_lambda_permission` grants invocation to a principal using one statement
  ID. Scope service principals with `source_arn` and `source_account` where the
  event source supports them. Delete explicitly before replacing a statement
  with different permissions.
- `aws_lambda_event_source_mapping` connects an SQS queue ARN to a function or
  alias. Give the execution role permission to read and delete queue messages.
  The resource manages batch sizes from 1 to 10 and whether the mapping is enabled.
- `aws_lambda_invoke` calls an existing function synchronously. Set `payload`
  to a Hash, Array, or JSON string. The resource stores parsed JSON in run
  state only. Use a stable alias and validate the returned data before using
  it for local configuration.

```ruby
aws_lambda_invoke 'service-discovery' do
  qualifier 'stable'
  payload({ environment: 'production' })
  return_key 'service-discovery-result'
end

template '/etc/example/upstreams.conf' do
  source 'upstreams.conf.erb'
  variables lazy {
    result = node.run_state.fetch('service-discovery-result')
    { upstreams: result.fetch('PdnsEniIps') }
  }
end
```

The invocation runs on every applicable converge. Use guards or notifications
with `action :nothing` when the call should be conditional. A handler should
tolerate repeat invocations. The SDK does not retry the call. Set
`read_timeout` in seconds if you need a different timeout from the 910-second default. The function runs in Lambda or the configured test
emulator. Chef consumes the result on its local node.
