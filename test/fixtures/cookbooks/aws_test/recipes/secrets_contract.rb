# frozen_string_literal: true

phase = ENV.fetch('SECRETS_CONTRACT_PHASE')
aws_secretsmanager_secret ENV.fetch('SECRETS_CONTRACT_NAME') do
  region 'us-west-2'
  secret_string(phase == 'create' ? 'fixture-first' : 'fixture-second')
end
