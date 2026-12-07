# frozen_string_literal: true

name = ENV.fetch('LAMBDA_CONTRACT_NAME')
phase = ENV.fetch('LAMBDA_CONTRACT_PHASE')
deleting = phase == 'delete'

if deleting
  aws_lambda_event_source_mapping 'fixture queue mapping' do
    region 'us-west-2'
    function_name "#{name}:current"
    queue_arn ENV.fetch('LAMBDA_CONTRACT_QUEUE')
    action :delete
  end

  aws_lambda_permission 'fixture-notification' do
    region 'us-west-2'
    function_name name
    action :delete
  end

  aws_lambda_alias 'current' do
    region 'us-west-2'
    function_name name
    action :delete
  end
end

unless deleting
  aws_lambda_layer name do
    region 'us-west-2'
    zip_path ENV.fetch('LAMBDA_CONTRACT_LAYER')
    compatible_runtimes ['python3.12']
    return_key 'lambda-contract-layer'
  end
end

aws_lambda_function name do
  region 'us-west-2'
  zip_path ENV.fetch('LAMBDA_CONTRACT_CODE')
  runtime 'python3.12'
  handler 'index.handler'
  role_arn ENV.fetch('LAMBDA_CONTRACT_ROLE')
  timeout(phase == 'create' ? 5 : 10)
  layers(lazy { [node.run_state.fetch('lambda-contract-layer')] }) unless deleting
  return_key 'lambda-contract-version'
  action(deleting ? :delete : [:create, :publish])
end

if deleting
  aws_lambda_layer name do
    region 'us-west-2'
    version_number 1
    action :delete
  end
end

unless deleting
  aws_lambda_alias 'current' do
    region 'us-west-2'
    function_name name
    function_version lazy { node.run_state.fetch('lambda-contract-version') }
  end

  aws_lambda_permission 'fixture-notification' do
    region 'us-west-2'
    function_name name
    principal 's3.amazonaws.com'
    source_arn "arn:aws:s3:::#{name}"
  end

  aws_lambda_event_source_mapping 'fixture queue mapping' do
    region 'us-west-2'
    function_name "#{name}:current"
    queue_arn ENV.fetch('LAMBDA_CONTRACT_QUEUE')
    batch_size(phase == 'create' ? 5 : 10)
    enabled(phase == 'update')
  end

  aws_lambda_invoke name do
    region 'us-west-2'
    qualifier 'current'
    payload({ request: 'fixture-request' })
    return_key 'lambda-contract-result'
    not_if { ENV['LAMBDA_CONTRACT_REPEAT'] == 'true' }
  end

  ruby_block 'consume Lambda JSON from Chef run state' do
    not_if { ENV['LAMBDA_CONTRACT_REPEAT'] == 'true' }
    block do
      expected = { 'generation' => phase == 'create' ? 'first' : 'second', 'request' => 'fixture-request' }
      raise 'Unexpected Lambda result' unless node.run_state['lambda-contract-result'] == expected
    end
  end
end
