# frozen_string_literal: true

require 'json'

provides :aws_lambda_invoke
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2

property :function_name, String, name_property: true
property :qualifier, String
property :read_timeout, Integer, default: 910, callbacks: { 'must be positive' => lambda(&:positive?) }
property :payload, [Hash, Array, String], default: {}, sensitive: true
property :return_key, String, required: true
property :sensitive, [true, false], default: true

default_action :invoke

action :invoke do
  converge_by("invoke Lambda function #{new_resource.function_name}") do
    node.run_state.delete(new_resource.return_key)
    request = { function_name: new_resource.function_name, qualifier: new_resource.qualifier,
                invocation_type: 'RequestResponse', log_type: 'None', payload: json_payload }.compact
    result = lambda_client(http_read_timeout: new_resource.read_timeout, retry_limit: 0, max_attempts: 1).invoke(**request)
    raise "Lambda function #{new_resource.function_name} reported an execution error" if result.function_error

    node.run_state[new_resource.return_key] = parse_lambda_json(result.payload.read, 'response')
  end
end

action_class do
  include AwsCookbook::Lambda

  def json_payload
    value = new_resource.payload
    return JSON.generate(value) unless value.is_a?(String)

    parse_lambda_json(value, 'request')
    value
  end

  def parse_lambda_json(value, direction)
    JSON.parse(value)
  rescue JSON::ParserError
    raise "Lambda #{direction} is not valid JSON", cause: nil
  end
end
