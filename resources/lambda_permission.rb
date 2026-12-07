# frozen_string_literal: true

require 'json'

provides :aws_lambda_permission
unified_mode true

use '_partial/_aws_common'

include AwsCookbook::Ec2

property :statement_id, String, name_property: true
property :function_name, String, required: true
property :qualifier, String
property :principal, String, required: [:create]
property :source_arn, String
property :source_account, String

action :create do
  policy, statement = permission_policy
  if statement
    unless permission_matches?(statement)
      raise "Lambda permission #{new_resource.statement_id} differs. Delete that statement explicitly before replacing it."
    end
  else
    converge_by("add Lambda permission #{new_resource.statement_id}") do
      options = { statement_id: new_resource.statement_id, action: 'lambda:InvokeFunction', principal: new_resource.principal,
                  source_arn: new_resource.source_arn, source_account: new_resource.source_account, revision_id: policy&.revision_id }.compact
      lambda_client.add_permission(**function_options, **options)
    end
  end
end

action :delete do
  policy, statement = permission_policy
  if statement
    converge_by("remove Lambda permission #{new_resource.statement_id}") do
      lambda_client.remove_permission(**function_options, statement_id: new_resource.statement_id, revision_id: policy.revision_id)
    end
  end
end

action_class do
  include AwsCookbook::Lambda

  def function_options
    { function_name: new_resource.function_name, qualifier: new_resource.qualifier }.compact
  end

  def permission_policy
    result = lambda_client.get_policy(**function_options)
    statement = Array(JSON.parse(result.policy)['Statement']).find { |entry| entry['Sid'] == new_resource.statement_id }
    [result, statement]
  rescue Aws::Lambda::Errors::ResourceNotFoundException
    [nil, nil]
  end

  def permission_matches?(statement)
    principal = statement['Principal']
    if principal.is_a?(Hash)
      values = principal.values.flatten
      principal = values.first if values.length == 1
    end
    expected_principal = new_resource.principal
    if expected_principal.match?(/\A[0-9]{12}\z/)
      partition = statement.fetch('Resource').split(':')[1]
      expected_principal = "arn:#{partition}:iam::#{expected_principal}:root"
    end
    condition = {}
    condition['ArnLike'] = { 'AWS:SourceArn' => new_resource.source_arn } if new_resource.source_arn
    condition['StringEquals'] = { 'AWS:SourceAccount' => new_resource.source_account } if new_resource.source_account
    actual_condition = statement.fetch('Condition', {}).transform_values do |entries|
      entries.transform_keys(&:downcase)
    end
    expected_condition = condition.transform_values { |entries| entries.transform_keys(&:downcase) }
    statement['Effect'] == 'Allow' && Array(statement['Action']) == ['lambda:InvokeFunction'] &&
      principal == expected_principal && actual_condition == expected_condition
  end
end
