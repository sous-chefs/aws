# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-lambda'

describe 'aws_lambda_invoke' do
  platform 'ubuntu', '24.04'
  step_into :aws_lambda_invoke

  let(:client) { Aws::Lambda::Client.new(region: 'us-west-2', stub_responses: true) }

  before do
    stubbed_client = client
    allow(Aws::Lambda::Client).to receive(:new).and_return(stubbed_client)
  end

  def converge_invoke(request = { source: 'fixture' })
    chef_runner_instance.converge_block do
      aws_lambda_invoke 'example' do
        region 'us-west-2'
        qualifier 'stable'
        payload request
        return_key 'lambda-result'
      end
    end
  end

  it 'invokes synchronously and returns parsed JSON in run state' do
    client.stub_responses(:invoke, payload: '{"ips":["192.0.2.15"]}')

    run = converge_invoke

    expect(Aws::Lambda::Client).to have_received(:new).with(hash_including(http_read_timeout: 910, retry_limit: 0, max_attempts: 1))
    expect(client.api_requests.last[:params]).to include(
      invocation_type: 'RequestResponse', function_name: 'example', qualifier: 'stable',
      log_type: 'None', payload: '{"source":"fixture"}'
    )
    expect(run.node.run_state['lambda-result']).to eq('ips' => ['192.0.2.15'])
  end

  it 'fails clearly on a function error even when Lambda returns a body' do
    client.stub_responses(:invoke, function_error: 'Unhandled', payload: '{"message":"fixture-detail"}')

    expect { converge_invoke }.to raise_error(RuntimeError, /reported an execution error/)
  end

  it 'rejects malformed response JSON without echoing it' do
    client.stub_responses(:invoke, payload: 'fixture-malformed-response')

    expect { converge_invoke }.to raise_error(RuntimeError, /Lambda response is not valid JSON/) do |error|
      expect(error.message).not_to include('fixture-malformed-response')
    end
  end

  it 'rejects malformed request JSON before invoking' do
    expect { converge_invoke('fixture-malformed-request') }.to raise_error(RuntimeError, /Lambda request is not valid JSON/) do |error|
      expect(error.message).not_to include('fixture-malformed-request')
    end
    expect(client.api_requests).to be_empty
  end
end
