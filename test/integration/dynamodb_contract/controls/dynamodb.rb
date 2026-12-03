# frozen_string_literal: true

require 'aws-sdk-dynamodb'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

table_name = ENV.fetch('DYNAMODB_CONTRACT_TABLE')
client = Aws::DynamoDB::Client.new(region: ENV.fetch('DYNAMODB_CONTRACT_REGION'), **AwsIntegration.emulator_options)

control 'dynamodb-table' do
  describe 'the Chef-managed DynamoDB table' do
    subject { client.describe_table(table_name: table_name).table }
    its('table_status') { should eq 'ACTIVE' }
    its('key_schema') { should contain_exactly(have_attributes(attribute_name: 'id', key_type: 'HASH')) }
    its('attribute_definitions') { should contain_exactly(have_attributes(attribute_name: 'id', attribute_type: 'S')) }
    its('provisioned_throughput.read_capacity_units') { should eq 2 }
    its('provisioned_throughput.write_capacity_units') { should eq 3 }
  end
end
