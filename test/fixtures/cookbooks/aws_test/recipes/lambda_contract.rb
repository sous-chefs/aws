# frozen_string_literal: true

name = ENV.fetch('LAMBDA_CONTRACT_NAME')
phase = ENV.fetch('LAMBDA_CONTRACT_PHASE')
deleting = phase == 'delete'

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
