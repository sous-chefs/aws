# frozen_string_literal: true

require 'aws-sdk-secretsmanager'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

client = Aws::SecretsManager::Client.new(region: 'us-west-2', **AwsIntegration.emulator_options)
name = ENV.fetch('SECRETS_CONTRACT_NAME')
phase = ENV.fetch('SECRETS_CONTRACT_PHASE')

control 'secret-value' do
  describe 'the current value of the Chef-managed secret' do
    it 'matches the expected fixture' do
      expected = phase == 'create' ? 'fixture-first' : 'fixture-second'
      expect(client.get_secret_value(secret_id: name, version_stage: 'AWSCURRENT').secret_string == expected).to eq true
    end
  end
end

control 'secret-deletion' do
  describe 'the Chef-managed secret pending deletion' do
    subject { client.describe_secret(secret_id: name) }
    its('deleted_date') { should be_a Time }
  end
end
