# frozen_string_literal: true

require 'aws-sdk-cloudwatch'
require 'aws-sdk-cloudwatchlogs'
require 'aws-sdk-sts'
require 'English'
require 'securerandom'
require 'tmpdir'
require_relative '../aws_emulator/harness'

abort 'Live mode requires AWS_CLOUDWATCH_TEST_LIVE=1' unless ENV['AWS_CLOUDWATCH_TEST_LIVE'] == '1'
region = 'us-west-2'
account = ENV.fetch('AWS_CLOUDWATCH_TEST_ACCOUNT')
abort 'Unexpected AWS account' unless Aws::STS::Client.new(region: region).get_caller_identity.account == account

name = "sous-chefs-cloudwatch-#{SecureRandom.hex(12)}"
env = { 'CLOUDWATCH_CONTRACT_NAME' => name, 'CLOUDWATCH_CONTRACT_LIVE' => '1' }
cloudwatch = Aws::CloudWatch::Client.new(region: region)
logs = Aws::CloudWatchLogs::Client.new(region: region)

Dir.mktmpdir('cloudwatch-live-') do |workspace|
  services = { 'cloudwatch' => :cloudwatch, 'cloudwatchlogs' => :cloudwatchlogs }
  harness = AwsIntegration::Harness.new(__dir__, File.realpath(workspace), recipe: 'aws_test::cloudwatch_contract', emulator: false, service: services)
  begin
    harness.converge(env.merge('CLOUDWATCH_CONTRACT_PHASE' => 'create'))
    log_stream = { log_group_name: name, log_stream_name: 'live' }
    logs.create_log_stream(**log_stream)
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 600
    loop do
      timestamp = (Time.now.to_f * 1000).to_i
      response = logs.put_log_events(**log_stream, log_events: [{ timestamp: timestamp, message: 'ERROR live acceptance event' }])
      raise 'CloudWatch Logs rejected the test event' if response.rejected_log_events_info

      alarm = cloudwatch.describe_alarms(alarm_names: [name]).metric_alarms.first
      break if alarm&.state_value == 'ALARM'
      raise 'CloudWatch alarm did not enter ALARM after ingesting matching events' if Process.clock_gettime(Process::CLOCK_MONOTONIC) >= deadline

      sleep 30
    end
    puts 'Matching log events caused the metric alarm to enter ALARM'
  ensure
    test_error = $ERROR_INFO
    cleanup = {
      'alarm' => -> { cloudwatch.delete_alarms(alarm_names: [name]) },
      'metric filter' => -> { logs.delete_metric_filter(log_group_name: name, filter_name: 'error-count') },
      'log group' => -> { logs.delete_log_group(log_group_name: name) },
    }
    cleanup_errors = cleanup.filter_map do |resource, remove|
      remove.call
      nil
    rescue Aws::CloudWatchLogs::Errors::ResourceNotFoundException
      nil
    rescue StandardError => e
      "Could not delete #{resource} for #{name}: #{e.message}"
    end
    cleanup_errors.each { |error| warn error }
    raise 'CloudWatch live test cleanup failed' if test_error.nil? && !cleanup_errors.empty?
  end
end
