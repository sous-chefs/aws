# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-s3'

describe 'aws_s3_bucket_policy' do
  platform 'ubuntu', '24.04'
  step_into :aws_s3_bucket_policy

  let(:client) { Aws::S3::Client.new(region: 'eu-west-2', stub_responses: true) }
  let(:operations) { client.api_requests.map { |request| request[:operation_name] } }

  before do
    stubbed_client = client
    allow(Aws::S3::Client).to receive(:new).and_return(stubbed_client)
  end

  let(:document) { { Version: '2012-10-17', Statement: [{ Effect: 'Deny', Principal: '*', Action: 's3:*', Resource: '*' }] } }
  let(:operation) { :configure }

  def converge_policy
    desired = document
    requested_action = operation
    chef_runner_instance.converge_block do
      aws_s3_bucket_policy 'app-config' do
        region 'eu-west-2'
        policy desired if desired
        action requested_action
      end
    end
  end

  def policy_response(body)
    { status_code: 200, headers: { 'content-type' => 'application/json' }, body: body }
  end

  it 'writes a missing policy and skips a repeat converge with differently formatted JSON' do
    client.stub_responses(:get_bucket_policy, ['NoSuchBucketPolicy', policy_response(JSON.pretty_generate(document.to_a.reverse.to_h))])

    converge_policy
    converge_policy

    expect(operations).to eq(%i(get_bucket_policy put_bucket_policy get_bucket_policy))
    expect(JSON.parse(client.api_requests[1][:params][:policy])).to eq(JSON.parse(JSON.generate(document)))
  end

  it 'replaces a policy whose contents differ' do
    client.stub_responses(:get_bucket_policy, policy_response('{"Version":"2012-10-17","Statement":[]}'))

    converge_policy

    expect(operations).to eq(%i(get_bucket_policy put_bucket_policy))
  end

  it 'propagates access denial without replacing the policy' do
    client.stub_responses(:get_bucket_policy, 'AccessDenied')

    expect { converge_policy }.to raise_error(Aws::S3::Errors::AccessDenied)
    expect(operations).to eq([:get_bucket_policy])
  end

  context 'with invalid JSON' do
    let(:document) { '{' }

    it 'rejects the input before contacting S3' do
      expect { converge_policy }.to raise_error(Chef::Exceptions::ValidationFailed, /valid JSON/)
      expect(operations).to be_empty
    end
  end

  context 'when deleting' do
    let(:operation) { :delete }
    let(:document) { nil }

    it 'deletes an existing policy and skips deletion if it is already absent' do
      client.stub_responses(:get_bucket_policy, [policy_response('{"Statement":[]}'), 'NoSuchBucketPolicy'])

      converge_policy
      converge_policy

      expect(operations).to eq(%i(get_bucket_policy delete_bucket_policy get_bucket_policy))
    end
  end
end
