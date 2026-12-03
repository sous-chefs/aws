# frozen_string_literal: true

require 'securerandom'
require 'tmpdir'
require_relative '../aws_emulator/harness'

abort 'Usage: run.rb emulator' unless ARGV == ['emulator']

env = { 'SQS_CONTRACT_PREFIX' => "sous-chefs-sqs-#{SecureRandom.hex(12)}" }
Dir.mktmpdir('sqs-contract-') do |workspace|
  harness = AwsIntegration::Harness.new(__dir__, File.realpath(workspace), recipe: 'aws_test::sqs_contract', emulator: true, service: { 'sqs' => :sqs, 'sts' => :sts })
  %w(create update preserve reencrypt reset delete).each do |phase|
    phase_env = env.merge('SQS_CONTRACT_PHASE' => phase)
    harness.converge(phase_env, unchanged: phase == 'preserve')
    harness.verify('sqs-lifecycle', phase_env)
    harness.converge(phase_env, unchanged: true)
  end
end
