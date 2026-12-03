# frozen_string_literal: true

require 'aws-sdk-cloudwatch'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

phase = ENV.fetch('CLOUDWATCH_CONTRACT_PHASE')
cloudwatch = Aws::CloudWatch::Client.new(region: 'us-west-2', **AwsIntegration.emulator_options)
alarms = cloudwatch.describe_alarms(alarm_names: [ENV.fetch('CLOUDWATCH_CONTRACT_NAME')]).metric_alarms

control 'cloudwatch-lifecycle' do
  if phase == 'delete'
    describe alarms do
      it { should be_empty }
    end
  else
    describe alarms.first do
      its('namespace') { should eq 'SousChefs/Integration' }
      its('threshold') { should eq 10 }
      its('datapoints_to_alarm') { should eq(phase == 'update' ? 3 : 2) }
      its('treat_missing_data') { should eq 'notBreaching' }
      its('actions_enabled') { should eq(%w(enable update).include?(phase)) }
    end
  end
end
