# frozen_string_literal: true

require 'securerandom'
require 'tmpdir'
require 'aws-sdk-secretsmanager'
require_relative '../aws_emulator/harness'

abort 'Usage: run.rb emulator' unless ARGV == ['emulator']

name = "sous-chefs-secrets-#{SecureRandom.hex(8)}"
env = { 'SECRETS_CONTRACT_NAME' => name }
client = Aws::SecretsManager::Client.new(region: 'us-west-2', **AwsIntegration.emulator_options)

Dir.mktmpdir('secrets-contract-') do |workspace|
  harness = AwsIntegration::Harness.new(__dir__, File.realpath(workspace), recipe: 'aws_test::secrets_contract',
                                                                           emulator: true, service: { 'secretsmanager' => :secretsmanager, 'ssm' => :ssm })
  begin
    hidden_values = %w(fixture-first fixture-second)
    %w(create update).each do |phase|
      phase_env = env.merge('SECRETS_CONTRACT_PHASE' => phase)
      harness.converge(phase_env, hidden_values: hidden_values)
      harness.converge(phase_env.merge('SECRETS_CONTRACT_REPEAT' => 'true'), unchanged: true, hidden_values: hidden_values)
      harness.verify('secret-value', phase_env)
    end
    removed = env.merge('SECRETS_CONTRACT_PHASE' => 'delete')
    harness.converge(removed)
    harness.converge(removed, unchanged: true)
    harness.verify('secret-deletion', removed)
  ensure
    begin
      client.delete_secret(secret_id: name, force_delete_without_recovery: true)
    rescue Aws::SecretsManager::Errors::ResourceNotFoundException
      nil
    end
  end
end
