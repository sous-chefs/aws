# Application and Network Load Balancers

Use `aws_elbv2_load_balancer` with type `application` for ALB or `network`
for NLB. Both types use `aws_elbv2_target_group` for instance or IP targets
and `aws_elbv2_listener` for forwarding traffic.

- Load balancers use their resource name by default. On create, supply
  `subnets` and optionally `scheme`, `security_groups`, `ip_address_type`, and
  `tags`. Updates reconcile subnets and explicitly managed settings. AWS
  restricts subnet and security group changes for some NLB configurations.
  The type and scheme are fixed at creation.
- Target groups require `protocol`, `port`, and `vpc_id` for create.
  The target type defaults to `instance`. Set `health_check` with SDK option
  names such as `health_check_path` and `health_check_interval_seconds`.
  Set `targets` to the full desired list of registrations, or omit it to
  leave registrations alone. Target ports default to the target group's
  port. Explicit tags update the named keys.
- Listeners use the load balancer name and port as their identity. Set
  `protocol` and `target_group_name` to forward traffic. For HTTPS or TLS
  listeners supply a certificate ARN. Changing an existing listener from
  HTTP to HTTPS or from TCP to TLS also requires an SSL policy.

```ruby
aws_elbv2_load_balancer 'orders' do
  type 'application'
  scheme 'internal'
  subnets %w(subnet-0123456789abcdef0 subnet-0123456789abcdef1)
end

aws_elbv2_target_group 'orders' do
  protocol 'HTTP'
  port 8080
  vpc_id 'vpc-0123456789abcdef0'
  target_type 'ip'
  health_check(health_check_path: '/health')
  targets [{ id: '10.0.0.10' }]
end

aws_elbv2_listener 'orders-http' do
  load_balancer_name 'orders'
  target_group_name 'orders'
  protocol 'HTTP'
  port 80
end
```

For an NLB, set the load balancer type to `network` and use a compatible
protocol such as `TCP` on the listener and target group. For removal, delete
listeners before deleting their load balancers or target groups.
