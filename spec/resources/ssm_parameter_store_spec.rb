# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-ssm'

describe 'aws_ssm_parameter_store' do
  step_into :aws_ssm_parameter_store
  platform 'ubuntu', '24.04'

  let(:client) { Aws::SSM::Client.new(region: 'us-west-2', stub_responses: true) }
  let(:reference) { '/aws/reference/secretsmanager/application' }

  before do
    stubbed_client = client
    allow(Aws::SSM::Client).to receive(:new).and_return(stubbed_client)
  end

  def converge_reference(operation)
    parameter = reference
    chef_runner_instance.converge_block do
      aws_ssm_parameter_store parameter do
        region 'us-west-2'
        with_decryption true
        return_key 'reference-result'
        action operation
      end
    end
  end

  %i(create delete).each do |operation|
    it "rejects #{operation} on a Secrets Manager reference before calling AWS" do
      expect { converge_reference(operation) }.to raise_error(ArgumentError, /read-only in SSM/)
      expect(client.api_requests).to be_empty
    end
  end

  it 'still forwards decrypted reads to SSM' do
    client.stub_responses(:get_parameter, parameter: { name: reference, value: 'fixture-secret' })

    run = converge_reference(:get)

    expect(client.api_requests.last[:params]).to eq(name: reference, with_decryption: true)
    expect(run.node.run_state['reference-result']).to eq('fixture-secret')
  end
end
