# aws_secretsmanager_secret

Create a Secrets Manager secret or update its current string value. An identical
value leaves the current version in place. Supply the string from a sensitive
source and keep the value out of persistent Chef node attributes.

```ruby
aws_secretsmanager_secret 'applications/orders' do
  region 'us-west-2'
  secret_string lazy { node.run_state.fetch('orders_secret') }
end
```

Updating a secret requires permission to read and write its current value.
The resource uses the shared AWS region and credential properties.
