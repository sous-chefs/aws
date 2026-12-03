# frozen_string_literal: true

prefix = ENV.fetch('ORCHESTRATION_CONTRACT_PREFIX')
aws_region = ENV.fetch('ORCHESTRATION_CONTRACT_REGION')
operation = ENV.fetch('ORCHESTRATION_CONTRACT_ACTION').to_sym
zone = "#{prefix}.example.com"

aws_cloudformation_stack prefix do
  region aws_region
  template_source 'template.json'
  parameters [{ parameter_key: 'Environment', parameter_value: 'integration' }]
  action operation
end

aws_cloudwatch prefix do
  region aws_region
  namespace 'SousChefs/Integration'
  metric_name 'Requests'
  statistic 'Sum'
  period 60
  evaluation_periods 2
  threshold 10
  comparison_operator 'GreaterThanThreshold'
  action operation
end

aws_kinesis_stream prefix do
  region aws_region
  starting_shard_count 2
  action operation
end

if operation == :create
  aws_route53_zone zone do
    region aws_region
    description 'Sous Chefs emulator integration'
  end
end

aws_route53_record "www.#{zone}" do
  region aws_region
  zone_name "#{zone}."
  type 'A'
  ttl 60
  value '192.0.2.10'
  fail_on_error true
  action operation
end

if operation == :delete
  aws_route53_zone zone do
    region aws_region
    action :delete
  end
end
