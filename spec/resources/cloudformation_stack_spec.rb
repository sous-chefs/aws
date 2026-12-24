# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-cloudformation'
require 'digest'

describe 'aws_cloudformation_stack' do
  step_into :aws_cloudformation_stack
  platform 'ubuntu', '24.04'

  let(:client) { Aws::CloudFormation::Client.new(region: 'us-west-2', stub_responses: true) }
  let(:body) { '{"Resources":{}}' }
  let(:remote) { { template_url: 'https://example.s3.amazonaws.com/stack.json', template_sha256: Digest::SHA256.hexdigest(body) } }
  let(:requests) { client.api_requests.map { |request| request.values_at(:operation_name, :params) } }

  before do
    allow(Aws::CloudFormation::Client).to receive(:new).and_return(client)
    stack = { stack_name: 'test', creation_time: Time.now, stack_status: 'CREATE_COMPLETE',
              parameters: [{ parameter_key: 'Env', parameter_value: 'dev' }] }
    client.stub_responses(:describe_stacks, stacks: [stack])
    client.stub_responses(:get_template, template_body: body)
  end

  def converge_stack(**options)
    chef_runner_instance.converge_block do
      aws_cloudformation_stack 'test' do
        region 'us-west-2'
        options.each { |key, value| public_send(key, value) }
      end
    end
  end

  def missing_stack(message = 'Stack with id test does not exist')
    client.stub_responses(:describe_stacks, Aws::CloudFormation::Errors::ValidationError.new(nil, message))
  end

  it 'reads the existing cookbook file when using template_source' do
    missing_stack
    runner = chef_runner_instance
    runner.node.default['aws_test'] = { 'key_id' => 'stub', 'access_key' => 'stub' }
    runner.converge('aws_test::cfn_stack')
    expected = File.read(File.expand_path('../../test/fixtures/cookbooks/aws_test/files/default/cloudformation-test-stack.json', __dir__))
    expect(requests.assoc(:create_stack).last[:template_body]).to eq(expected)
  end

  it 'requires a digest for URL comparison' do
    expect { converge_stack(template_url: remote[:template_url]) }.to raise_error(ArgumentError, /template_sha256/)
    expect(requests).to be_empty
  end

  it 'creates from a URL without downloading a template' do
    missing_stack
    converge_stack(**remote)
    expect(requests.last.first).to eq(:create_stack)
    expect(requests.last.last[:template_url]).to eq(remote[:template_url])
    expect(requests.last.last).not_to have_key(:template_body)
  end

  it 'skips a matching original template and retained parameter' do
    converge_stack(**remote, parameters: [{ parameter_key: 'Env', use_previous_value: true }])
    expect(requests.map(&:first)).to eq(%i(describe_stacks get_template))
    expect(requests.last.last[:template_stage]).to eq('Original')
  end

  it 'updates a changed remote template' do
    client.stub_responses(:get_template, template_body: 'old')
    converge_stack(**remote)
    expect(requests.last.first).to eq(:update_stack)
    expect(requests.last.last[:template_url]).to eq(remote[:template_url])
    expect(requests.last.last).not_to have_key(:disable_rollback)
  end

  it 'updates newly managed parameters with an inline template' do
    converge_stack(template_body: body, parameters: [{ parameter_key: 'Colour', parameter_value: 'red' }])
    expect(requests.last.first).to eq(:update_stack)
    expect(requests.last.last[:template_body]).to eq(body)
  end

  it 'deletes an existing stack without a template' do
    converge_stack(action: :delete)
    expect(requests.last).to eq([:delete_stack, { stack_name: 'test' }])
  end

  it 'skips deletion of an absent stack' do
    missing_stack
    converge_stack(action: :delete)
    expect(requests.map(&:first)).to eq([:describe_stacks])
  end

  it 'propagates unrelated validation errors' do
    missing_stack('Invalid stack name')
    expect { converge_stack(template_body: body) }.to raise_error(Aws::CloudFormation::Errors::ValidationError, /Invalid stack/)
    expect(requests.map(&:first)).to eq([:describe_stacks])
  end

  it 'rejects mixed template inputs locally' do
    expect { converge_stack(**remote, template_source: 'file') }.to raise_error(ArgumentError, /exactly one/)
    expect(requests).to be_empty
  end

  it 'rejects insecure URLs locally' do
    expect { converge_stack(template_url: 'http://example.com/template') }.to raise_error(ArgumentError, /HTTPS/)
    expect(requests).to be_empty
  end
end
