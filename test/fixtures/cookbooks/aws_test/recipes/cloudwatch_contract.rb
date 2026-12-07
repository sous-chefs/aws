# frozen_string_literal: true

phase = ENV.fetch('CLOUDWATCH_CONTRACT_PHASE')
updated = %w(update remove_filter).include?(phase)
live = ENV['CLOUDWATCH_CONTRACT_LIVE'] == '1'
breaching_periods = updated ? 3 : 2
name = ENV.fetch('CLOUDWATCH_CONTRACT_NAME')
filter = 'error-count'
delete = phase == 'delete'
remove_filter = %w(remove_filter delete).include?(phase)

unless delete
  aws_cloudwatch_log_group name do
    region 'us-west-2'
    retention 7 if phase == 'create'
    retention :never_expire if phase == 'update'
    tags({ 'Suite' => 'cloudwatch', 'Initial' => 'yes' }) if phase == 'create'
    tags({ 'Suite' => 'updated' }) if phase == 'update'
  end
end

aws_cloudwatch_log_metric_filter filter do
  region 'us-west-2'
  log_group_name name
  filter_pattern phase == 'update' ? 'FATAL' : 'ERROR'
  metric_namespace 'SousChefs/Integration'
  metric_name "Errors-#{name}"
  action(remove_filter ? :delete : :create)
  only_if { remove_filter || %w(create update).include?(phase) }
end

if delete
  aws_cloudwatch_log_group name do
    region 'us-west-2'
    action :delete
  end
end

aws_cloudwatch name do
  region 'us-west-2'
  namespace 'SousChefs/Integration'
  metric_name "Errors-#{name}"
  statistic 'Sum'
  period 60
  evaluation_periods 3
  datapoints_to_alarm(live ? 1 : breaching_periods)
  threshold(live ? 0 : 10)
  comparison_operator 'GreaterThanThreshold'
  treat_missing_data 'notBreaching'
  actions_enabled updated
  action({ 'enable' => :enable_action, 'disable' => :disable_action, 'delete' => :delete }.fetch(phase, :create))
end
