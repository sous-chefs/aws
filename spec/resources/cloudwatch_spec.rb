# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-cloudwatch'

describe 'aws_cloudwatch' do
  step_into %w(aws_cloudwatch)
  platform 'ubuntu'

  recipe do
    aws_cloudwatch 'example-alarm' do
      action :nothing
    end
  end

  it 'compiles cleanly' do
    expect { chef_run }.not_to raise_error
  end

  it 'preserves configured actions when updating an alarm without action properties' do
    client = Aws::CloudWatch::Client.new(region: 'us-west-2', stub_responses: true)
    allow(Aws::CloudWatch::Client).to receive(:new).and_return(client)
    target = 'arn:aws:sns:us-west-2:123456789012:alerts'
    client.stub_responses(:describe_alarms, metric_alarms: [{ actions_enabled: false, alarm_actions: [target] }])

    chef_runner_instance.converge_block do
      aws_cloudwatch 'example-alarm' do
        region 'us-west-2'
        namespace 'Example'
        metric_name 'Errors'
        statistic 'Sum'
        evaluation_periods 3
        datapoints_to_alarm 2
        period 60
        threshold 10
        comparison_operator 'GreaterThanThreshold'
      end
    end

    expect(client.api_requests.last).to include(operation_name: :put_metric_alarm)
    expect(client.api_requests.last[:params]).to include(actions_enabled: false, alarm_actions: [target], datapoints_to_alarm: 2)
  end
end
