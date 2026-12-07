# frozen_string_literal: true

require 'aws-sdk-lambda'
require 'digest'
require 'json'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

client = Aws::Lambda::Client.new(region: 'us-west-2', **AwsIntegration.emulator_options)
name = ENV.fetch('LAMBDA_CONTRACT_NAME')
phase = ENV.fetch('LAMBDA_CONTRACT_PHASE')

control 'lambda-deployed' do
  layer = client.list_layer_versions(layer_name: name).layer_versions.first
  describe 'the Chef-managed Lambda function' do
    subject { client.get_function_configuration(function_name: name) }
    its('code_sha_256') { should eq Digest::SHA256.file(ENV.fetch('LAMBDA_CONTRACT_CODE')).base64digest }
    its('timeout') { should eq(phase == 'create' ? 5 : 10) }
    its('layers') { should contain_exactly(have_attributes(arn: layer.layer_version_arn)) }
  end

  describe client.list_versions_by_function(function_name: name).versions.map(&:version).sort do
    it { should eq(phase == 'create' ? %w($LATEST 1) : %w($LATEST 1 2)) }
  end

  describe client.list_layer_versions(layer_name: name).layer_versions do
    its('size') { should eq 1 }
  end
  describe 'the stable Lambda alias' do
    subject { client.get_alias(function_name: name, name: 'current') }
    its('function_version') { should eq(phase == 'create' ? '1' : '2') }
  end

  describe 'the fixture Lambda permission' do
    subject { JSON.parse(client.get_policy(function_name: name).policy).fetch('Statement').map { |statement| statement.fetch('Sid') } }
    it { should contain_exactly 'fixture-notification' }
  end

  describe 'the SQS event source mapping' do
    subject { client.list_event_source_mappings(function_name: "#{name}:current", event_source_arn: ENV.fetch('LAMBDA_CONTRACT_QUEUE')).event_source_mappings.first }
    its('batch_size') { should eq(phase == 'create' ? 5 : 10) }
    its('state') { should eq(phase == 'create' ? 'Disabled' : 'Enabled') }
  end
end

control 'lambda-deleted' do
  describe 'the deleted fixture' do
    it 'has no function' do
      expect { client.get_function_configuration(function_name: name) }.to raise_error(Aws::Lambda::Errors::ResourceNotFoundException)
    end

    it 'has no layer version' do
      expect { client.get_layer_version(layer_name: name, version_number: 1) }.to raise_error(Aws::Lambda::Errors::ResourceNotFoundException)
    end
  end
end
