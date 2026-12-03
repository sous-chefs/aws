# frozen_string_literal: true

require 'aws-sdk-cloudformation'
require 'aws-sdk-kinesis'
require 'securerandom'
require 'tmpdir'
require_relative '../aws_emulator/harness'

abort 'Usage: run.rb emulator' unless ARGV == ['emulator']

region = 'us-west-2'
prefix = "sous-chefs-orchestration-#{SecureRandom.hex(12)}"
env = {
  'ORCHESTRATION_CONTRACT_PREFIX' => prefix,
  'ORCHESTRATION_CONTRACT_REGION' => region,
}
services = {
  'cloudformation' => :cloudformation,
  'cloudwatch' => :cloudwatch,
  'kinesis' => :kinesis,
  'route53' => :route53,
}

options = { region: region, **AwsIntegration.emulator_options }
cloudformation = Aws::CloudFormation::Client.new(**options)
kinesis = Aws::Kinesis::Client.new(**options)

Dir.mktmpdir('orchestration-contract-') do |workspace|
  workspace = File.realpath(workspace)
  harness = AwsIntegration::Harness.new(__dir__, workspace, emulator: true, service: services)
  fixture_files = File.join(workspace, 'cookbooks', 'aws_integration', 'files', 'default')
  FileUtils.mkdir_p(fixture_files)
  FileUtils.cp(File.join(__dir__, 'template.json'), fixture_files)

  create_env = env.merge('ORCHESTRATION_CONTRACT_ACTION' => 'create')
  harness.converge(create_env)
  cloudformation.wait_until(:stack_create_complete, stack_name: prefix)
  kinesis.wait_until(:stream_exists, stream_name: prefix)
  harness.verify('orchestration-created', env)
  harness.converge(create_env, unchanged: true)

  harness.converge(env.merge('ORCHESTRATION_CONTRACT_ACTION' => 'delete'))
  cloudformation.wait_until(:stack_delete_complete, stack_name: prefix)
  kinesis.wait_until(:stream_not_exists, stream_name: prefix)
  harness.verify('orchestration-deleted', env)
end
