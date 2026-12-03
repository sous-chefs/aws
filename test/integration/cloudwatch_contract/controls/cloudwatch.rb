# frozen_string_literal: true

require 'aws-sdk-cloudwatch'
require 'aws-sdk-cloudwatchlogs'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

phase = ENV.fetch('CLOUDWATCH_CONTRACT_PHASE')
name = ENV.fetch('CLOUDWATCH_CONTRACT_NAME')
options = { region: 'us-west-2', **AwsIntegration.emulator_options }
cloudwatch = Aws::CloudWatch::Client.new(**options)
logs = Aws::CloudWatchLogs::Client.new(**options)
alarms = cloudwatch.describe_alarms(alarm_names: [name]).metric_alarms
group = logs.describe_log_groups(log_group_name_prefix: name).log_groups.find { |item| item.log_group_name == name }

control 'cloudwatch-lifecycle' do
  if phase == 'delete'
    describe group do
      it { should be_nil }
    end
    describe alarms do
      it { should be_empty }
    end
  else
    describe group do
      its('retention_in_days') { should eq(%w(update remove_filter).include?(phase) ? nil : 7) }
    end
    describe logs.list_tags_log_group(log_group_name: name).tags do
      it { should eq(%w(update remove_filter).include?(phase) ? { 'Suite' => 'updated' } : { 'Suite' => 'cloudwatch', 'Initial' => 'yes' }) }
    end
    filters = logs.describe_metric_filters(log_group_name: name, filter_name_prefix: 'error-count').metric_filters
    if phase == 'remove_filter'
      describe filters do
        it { should be_empty }
      end
    else
      describe filters.first do
        its('filter_pattern') { should eq(phase == 'update' ? 'FATAL' : 'ERROR') }
        its('metric_transformations') { should include(have_attributes(metric_name: "Errors-#{name}", metric_namespace: 'SousChefs/Integration', metric_value: '1')) }
      end
    end
    describe alarms.first do
      its('namespace') { should eq 'SousChefs/Integration' }
      its('threshold') { should eq 10 }
      its('datapoints_to_alarm') { should eq(%w(update remove_filter).include?(phase) ? 3 : 2) }
      its('treat_missing_data') { should eq 'notBreaching' }
      its('actions_enabled') { should eq(%w(enable update remove_filter).include?(phase)) }
    end
  end
end
