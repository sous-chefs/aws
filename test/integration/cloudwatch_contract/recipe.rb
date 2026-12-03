# frozen_string_literal: true

phase = ENV.fetch('CLOUDWATCH_CONTRACT_PHASE')
aws_cloudwatch ENV.fetch('CLOUDWATCH_CONTRACT_NAME') do
  region 'us-west-2'
  namespace 'SousChefs/Integration'
  metric_name 'Errors'
  statistic 'Sum'
  period 60
  evaluation_periods 3
  datapoints_to_alarm phase == 'update' ? 3 : 2
  threshold 10
  comparison_operator 'GreaterThanThreshold'
  treat_missing_data 'notBreaching'
  actions_enabled phase == 'update'
  action({ 'enable' => :enable_action, 'disable' => :disable_action, 'delete' => :delete }.fetch(phase, :create))
end
