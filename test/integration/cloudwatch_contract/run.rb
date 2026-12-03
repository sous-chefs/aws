# frozen_string_literal: true

require 'securerandom'
require 'tmpdir'
require_relative '../aws_emulator/harness'

abort 'Usage: run.rb emulator' unless ARGV == ['emulator']

env = { 'CLOUDWATCH_CONTRACT_NAME' => "sous-chefs-cloudwatch-#{SecureRandom.hex(12)}" }
Dir.mktmpdir('cloudwatch-contract-') do |workspace|
  harness = AwsIntegration::Harness.new(__dir__, File.realpath(workspace), recipe: 'aws_test::cloudwatch_contract', emulator: true, service: { 'cloudwatch' => :cloudwatch, 'cloudwatchlogs' => :cloudwatchlogs })
  %w(create enable disable update remove_filter delete).each do |phase|
    phase_env = env.merge('CLOUDWATCH_CONTRACT_PHASE' => phase)
    harness.converge(phase_env)
    harness.verify('cloudwatch-lifecycle', phase_env)
    harness.converge(phase_env, unchanged: true)
  end
end
