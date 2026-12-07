# frozen_string_literal: true

require 'json'

name = ENV.fetch('IDENTITY_CONTRACT_NAME')
aws_region = ENV.fetch('IDENTITY_CONTRACT_REGION')
account = ENV.fetch('IDENTITY_CONTRACT_ACCOUNT')
phase = ENV.fetch('IDENTITY_CONTRACT_PHASE')
removing = phase == 'delete'
updated = phase == 'update'
resource_action = removing ? :delete : :create
iam_path = '/contract/'
policy_arn = "arn:aws:iam::#{account}:policy#{iam_path}#{name}"
policy_document = {
  Version: '2012-10-17',
  Statement: [{ Effect: 'Allow', Action: updated ? 's3:GetObject' : 's3:ListBucket', Resource: '*' }],
}.to_json
trust_document = {
  Version: '2012-10-17',
  Statement: [{ Effect: 'Allow', Principal: { Service: updated ? 'lambda.amazonaws.com' : 'ec2.amazonaws.com' }, Action: 'sts:AssumeRole' }],
}.to_json

aws_iam_policy name do
  region aws_region
  path iam_path
  policy_document policy_document
  action resource_action
end

aws_iam_user name do
  region aws_region
  path iam_path
  action resource_action
end

aws_iam_group name do
  region aws_region
  path iam_path
  members updated ? [] : [name]
  policy_members [policy_arn]
  action resource_action
end

aws_iam_role name do
  region aws_region
  path iam_path
  assume_role_policy_document trust_document
  policy_members updated ? [] : [policy_arn]
  action resource_action
end

parameter = "/#{name}/application/version"
value = updated ? 'second' : 'first'

aws_ssm_parameter_store parameter do
  region aws_region
  description 'Emulator integration contract'
  type 'SecureString'
  value value
  action resource_action
end

unless removing
  aws_ssm_parameter_store 'read one parameter' do
    region aws_region
    path parameter
    with_decryption true
    return_key 'identity_contract_parameter'
    action :get
  end

  aws_ssm_parameter_store 'read named parameters' do
    region aws_region
    path [parameter]
    with_decryption true
    return_key 'identity_contract_parameters'
    action :get_parameters
  end

  aws_ssm_parameter_store 'read parameter tree' do
    region aws_region
    path "/#{name}"
    recursive true
    with_decryption true
    return_key 'identity_contract_parameter_tree'
    action :get_parameters_by_path
  end

  ruby_block 'verify SSM values returned by cookbook actions' do
    not_if { ENV['IDENTITY_CONTRACT_REPEAT'] == 'true' }
    block do
      expected = {
        'identity_contract_parameter' => value,
        'identity_contract_parameters' => { parameter => value },
        'identity_contract_parameter_tree' => { 'application' => { 'version' => value } },
      }
      expected.each do |key, result|
        raise "Unexpected SSM return value for #{key}" unless node.run_state[key] == result
      end
    end
  end
end
