# frozen_string_literal: true

require 'aws-sdk-dynamodb'
require 'securerandom'
require 'tmpdir'
require_relative '../aws_emulator/harness'

abort 'Usage: run.rb emulator' unless ARGV == ['emulator']

region = 'us-west-2'
table = "sous-chefs-dynamodb-contract-#{SecureRandom.hex(12)}"
env = { 'DYNAMODB_CONTRACT_TABLE' => table, 'DYNAMODB_CONTRACT_REGION' => region }
client = Aws::DynamoDB::Client.new(region: region, **AwsIntegration.emulator_options)

Dir.mktmpdir('dynamodb-contract-') do |workspace|
  harness = AwsIntegration::Harness.new(__dir__, File.realpath(workspace), recipe: 'aws_test::dynamodb_contract', emulator: true, service: 'dynamodb')
  begin
    harness.converge(env)
    client.wait_until(:table_exists, table_name: table)
    harness.verify('dynamodb-table', env)
    harness.converge(env, unchanged: true)
  ensure
    begin
      client.delete_table(table_name: table)
      client.wait_until(:table_not_exists, table_name: table)
    rescue Aws::DynamoDB::Errors::ResourceNotFoundException
      # The create may have failed before the table existed.
    end
  end
end
