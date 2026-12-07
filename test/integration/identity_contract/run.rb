# frozen_string_literal: true

require 'securerandom'
require 'tmpdir'
require_relative '../aws_emulator/harness'

abort 'Usage: run.rb emulator' unless ARGV == ['emulator']

region = 'us-west-2'
name = "sous-chefs-identity-#{SecureRandom.hex(8)}"
sts = Aws::STS::Client.new(region: region, **AwsIntegration.emulator_options)
env = {
  'IDENTITY_CONTRACT_NAME' => name,
  'IDENTITY_CONTRACT_REGION' => region,
  'IDENTITY_CONTRACT_ACCOUNT' => sts.get_caller_identity.account,
}

Dir.mktmpdir('identity-contract-') do |workspace|
  services = { 'iam' => :iam, 'ssm' => :ssm, 'core' => :sts }
  harness = AwsIntegration::Harness.new(__dir__, File.realpath(workspace), recipe: 'aws_test::identity_contract', emulator: true, service: services)
  begin
    initial = env.merge('IDENTITY_CONTRACT_PHASE' => 'create')
    harness.converge(initial)
    harness.converge(initial.merge('IDENTITY_CONTRACT_REPEAT' => 'true'), unchanged: true)
    harness.verify('identity-present', initial)

    updated = env.merge('IDENTITY_CONTRACT_PHASE' => 'update')
    harness.converge(updated)
    harness.converge(updated.merge('IDENTITY_CONTRACT_REPEAT' => 'true'), unchanged: true)
    harness.verify('identity-present', updated)
  ensure
    removed = env.merge('IDENTITY_CONTRACT_PHASE' => 'delete')
    harness.converge(removed)
  end
  harness.verify('identity-absent', removed)
  harness.converge(removed, unchanged: true)
end
