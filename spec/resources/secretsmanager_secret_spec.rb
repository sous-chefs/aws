# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-secretsmanager'

describe 'aws_secretsmanager_secret' do
  platform 'ubuntu', '24.04'
  step_into :aws_secretsmanager_secret

  let(:client) { Aws::SecretsManager::Client.new(region: 'us-west-2', stub_responses: true) }
  let(:operations) { client.api_requests.map { |request| request[:operation_name] } }
  let(:arn) { 'arn:aws:secretsmanager:us-west-2:123456789012:secret:application-example' }

  before do
    stubbed_client = client
    allow(Aws::SecretsManager::Client).to receive(:new).and_return(stubbed_client)
  end

  def converge_secret(**properties)
    chef_runner_instance.converge_block do
      aws_secretsmanager_secret 'application' do
        region 'us-west-2'
        properties.each { |property, value| public_send(property, value) }
      end
    end
  end

  it 'creates a missing secret' do
    client.stub_responses(:describe_secret, 'ResourceNotFoundException')

    run = converge_secret(secret_string: 'fixture-secret')

    expect(run.find_resource(:aws_secretsmanager_secret, 'application').sensitive).to eq true
    expect(operations).to eq(%i(describe_secret create_secret))
    expect(client.api_requests.last[:params]).to include(name: 'application', secret_string: 'fixture-secret')
  end

  it 'updates a changed value and skips an unchanged value' do
    client.stub_responses(:describe_secret, arn: arn)
    client.stub_responses(:get_secret_value, [{ secret_string: 'old' }, { secret_string: 'fixture-secret' }])

    converge_secret(secret_string: 'fixture-secret')
    converge_secret(secret_string: 'fixture-secret')

    expect(operations).to eq(%i(describe_secret get_secret_value put_secret_value describe_secret get_secret_value))
    expect(client.api_requests[2][:params]).to include(secret_id: arn, secret_string: 'fixture-secret')
  end

  it 'refuses to write a new value while deletion is scheduled' do
    client.stub_responses(:describe_secret, arn: arn, deleted_date: Time.now)

    expect { converge_secret(secret_string: 'fixture-secret') }.to raise_error(RuntimeError, /scheduled for deletion/)
    expect(operations).to eq([:describe_secret])
  end

  it 'schedules deletion once and honours the recovery window' do
    client.stub_responses(:describe_secret, [{ arn: arn }, { arn: arn, deleted_date: Time.now }])

    converge_secret(action: :delete, recovery_window_in_days: 7)
    converge_secret(action: :delete, recovery_window_in_days: 7)

    expect(operations).to eq(%i(describe_secret delete_secret describe_secret))
    expect(client.api_requests[1][:params]).to eq(secret_id: arn, recovery_window_in_days: 7)
  end

  it 'skips deletion when a secret is absent' do
    client.stub_responses(:describe_secret, 'ResourceNotFoundException')

    converge_secret(action: :delete)

    expect(operations).to eq([:describe_secret])
  end
end
