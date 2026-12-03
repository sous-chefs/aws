# frozen_string_literal: true

aws_dynamodb_table ENV.fetch('DYNAMODB_CONTRACT_TABLE') do
  region ENV.fetch('DYNAMODB_CONTRACT_REGION')
  attribute_definitions [{ attribute_name: 'id', attribute_type: 'S' }]
  key_schema [{ attribute_name: 'id', key_type: 'HASH' }]
  provisioned_throughput({ read_capacity_units: 2, write_capacity_units: 3 })
end
