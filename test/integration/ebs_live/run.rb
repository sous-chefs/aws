# frozen_string_literal: true

require 'English'
require 'aws-sdk-ec2'
require 'aws-sdk-sts'
require 'securerandom'
require 'tmpdir'
require_relative '../aws_emulator/harness'

abort 'Set AWS_EBS_TEST_LIVE=1 to run against AWS' unless ENV['AWS_EBS_TEST_LIVE'] == '1'
region = ENV.fetch('AWS_EBS_TEST_REGION')
account = ENV.fetch('AWS_EBS_TEST_ACCOUNT')
abort 'Unexpected AWS account' unless Aws::STS::Client.new(region: region).get_caller_identity.account == account

ec2 = Aws::EC2::Client.new(region: region)
instance_id = ENV.fetch('AWS_EBS_TEST_INSTANCE')
key = ENV.fetch('AWS_EBS_TEST_KMS_KEY_ARN')
device = ENV.fetch('AWS_EBS_TEST_DEVICE', '/dev/sdp')
instance = ec2.describe_instances(instance_ids: [instance_id]).reservations.first.instances.first
abort 'Choose a running test instance with an available device' unless instance.state.name == 'running' && instance.block_device_mappings.none? { |mapping| mapping.device_name == device }

name = "sous-chefs-ebs-#{SecureRandom.hex(10)}"
filters = [{ name: 'tag:sous-chefs:ebs-test', values: [name] }]
env = {
  'EBS_TEST_REGION' => region, 'EBS_TEST_INSTANCE' => instance_id, 'EBS_TEST_KEY' => key,
  'EBS_TEST_ZONE' => instance.placement.availability_zone, 'EBS_TEST_DEVICE' => device, 'EBS_TEST_NAME' => name
}

begin
  Dir.mktmpdir('ebs-live-') do |workspace|
    harness = AwsIntegration::Harness.new(__dir__, File.realpath(workspace), recipe: 'aws_test::ebs_live', emulator: false, service: 'ec2')
    harness.converge(env)
    volume = ec2.describe_volumes(filters: filters).volumes.fetch(0)
    unless volume.encrypted && volume.kms_key_id == key &&
           volume.attachments.any? { |item| item.instance_id == instance_id && item.device == device && item.state == 'attached' }
      raise 'Volume encryption or attachment did not match'
    end
  end
ensure
  test_failure = $ERROR_INFO
  begin
    volumes = ec2.describe_volumes(filters: filters).volumes
    deadline = Process.clock_gettime(Process::CLOCK_MONOTONIC) + 60
    while test_failure && volumes.empty? && Process.clock_gettime(Process::CLOCK_MONOTONIC) < deadline
      sleep 3
      volumes = ec2.describe_volumes(filters: filters).volumes
    end
    warn "Verify that no EBS test volume remains with tag sous-chefs:ebs-test=#{name}" if test_failure && volumes.empty?
    volumes.each do |volume|
      next if %w(deleting deleted).include?(volume.state)

      if volume.attachments.any? { |item| item.instance_id == instance_id && item.device == device && item.state != 'detaching' }
        ec2.detach_volume(volume_id: volume.volume_id, instance_id: instance_id, device: device)
      end
      ec2.wait_until(:volume_available, volume_ids: [volume.volume_id])
      ec2.delete_volume(volume_id: volume.volume_id)
    rescue Aws::EC2::Errors::InvalidVolumeNotFound
      nil
    end
  rescue StandardError => cleanup_error
    warn "EBS cleanup failed for tag sous-chefs:ebs-test=#{name}: #{cleanup_error.message}"
    raise unless test_failure
  end
end
