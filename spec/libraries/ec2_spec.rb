# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-core'
require_relative '../../libraries/ec2'

describe AwsCookbook::Ec2 do
  let(:helper) { Object.new.extend(described_class) }
  let(:service) { double('service') }
  let(:keys) { { aws_access_key: 'test-key', aws_secret_access_key: 'test-secret', aws_session_token: 'test-token' } }
  let(:role) { { aws_assume_role_arn: 'example-role', aws_role_session_name: 'example-session' } }

  def build_client(**properties)
    defaults = keys.merge(role).transform_values { nil }
    allow(helper).to receive(:new_resource).and_return(double(defaults.merge(properties)))
    allow(helper).to receive(:stub_aws_responses?).and_return(false)
    allow(service).to receive(:new) { |options| options }
    helper.create_aws_interface(service, region: 'us-west-2', use_fips_endpoint: true)
  end

  it 'passes temporary source credentials and endpoint preferences through to STS' do
    sts = double('sts')
    expect(Aws::STS::Client).to receive(:new) do |options|
      expect(options).to include(region: 'us-west-2', use_fips_endpoint: true)
      expect(options[:credentials].session_token).to eq('test-token')
      sts
    end
    expect(Aws::AssumeRoleCredentials).to receive(:new).with(client: sts, role_arn: 'example-role', role_session_name: 'example-session').and_return(:provider)
    expect(build_client(**keys.merge(role))[:credentials]).to eq(:provider)
  end

  it 'allows STS to use the default chain when no keys are given' do
    expect(Aws::STS::Client).to receive(:new).with(hash_excluding(:credentials, :access_key_id, :secret_access_key))
    allow(Aws::AssumeRoleCredentials).to receive(:new).and_return(:provider)
    expect(build_client(**role)[:credentials]).to eq(:provider)
  end

  it 'leaves service authentication to the SDK by default' do
    expect(build_client).not_to have_key(:credentials)
  end

  it 'keeps explicit credentials out of debug messages' do
    allow(Chef::Log).to receive(:debug)
    expect(build_client(**keys)[:credentials].access_key_id).to eq('test-key')
    expect(Chef::Log).not_to have_received(:debug).with(/test-key|test-secret|test-token|http_proxy|credentials/)
  end

  it 'rejects incomplete source credentials' do
    keys.each { |key, value| expect { build_client(key => value) }.to raise_error(ArgumentError, /aws_access_key/) }
  end

  it 'rejects incomplete role settings' do
    role.each { |key, value| expect { build_client(key => value) }.to raise_error(ArgumentError, /aws_assume_role_arn/) }
  end
end
