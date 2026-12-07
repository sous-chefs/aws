aws_cloudformation_stack 'kitchen-test-stack' do
  aws_access_key node['aws_test']['key_id']
  aws_secret_access_key node['aws_test']['access_key']
  aws_session_token node['aws_test']['session_token']
  action :create
  template_source 'cloudformation-test-stack.json'
  parameters [{ parameter_key: 'Environment', parameter_value: 'integration' }]
end

aws_cloudformation_stack 'kitchen-test-stack' do
  aws_access_key node['aws_test']['key_id']
  aws_secret_access_key node['aws_test']['access_key']
  aws_session_token node['aws_test']['session_token']
  action :delete
end
