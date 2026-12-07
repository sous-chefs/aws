# frozen_string_literal: true

phase = ENV.fetch('SECRETS_CONTRACT_PHASE')
aws_secretsmanager_secret ENV.fetch('SECRETS_CONTRACT_NAME') do
  region 'us-west-2'
  if phase == 'delete'
    recovery_window_in_days 7
    action :delete
  else
    secret_string(phase == 'create' ? 'fixture-first' : 'fixture-second')
  end
end

aws_ssm_parameter_store 'read the secret through SSM' do
  region 'us-west-2'
  path "/aws/reference/secretsmanager/#{ENV.fetch('SECRETS_CONTRACT_NAME')}"
  with_decryption true
  return_key 'secrets-contract-reference'
  action :get
  not_if { phase == 'delete' }
end

ruby_block 'verify the SSM reference returned the current fixture value' do
  not_if { phase == 'delete' || ENV['SECRETS_CONTRACT_REPEAT'] == 'true' }
  block do
    expected = phase == 'create' ? 'fixture-first' : 'fixture-second'
    raise 'SSM reference returned an unexpected value' unless node.run_state['secrets-contract-reference'] == expected
  end
end
