# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-cloudwatchlogs'

describe 'CloudWatch Logs resources' do
  platform 'ubuntu', '24.04'
  step_into :aws_cloudwatch_log_group, :aws_cloudwatch_log_metric_filter

  let(:client) { Aws::CloudWatchLogs::Client.new(region: 'us-east-1', stub_responses: true) }

  before do
    stubbed_client = client
    allow(Aws::CloudWatchLogs::Client).to receive(:new).and_return(stubbed_client)
  end

  it 'creates a group and filter when region is omitted' do
    chef_runner_instance.converge_block do
      aws_cloudwatch_log_group 'application'
      aws_cloudwatch_log_metric_filter 'errors' do
        log_group_name 'application'
        filter_pattern 'ERROR'
        metric_namespace 'Example'
        metric_name 'Errors'
      end
    end

    expect(Aws::CloudWatchLogs::Client).to have_received(:new).with(hash_including(region: 'us-east-1')).twice
    expect(client.api_requests.map { |request| request[:operation_name] })
      .to eq(%i(describe_log_groups create_log_group describe_metric_filters put_metric_filter))
  end
end
