# frozen_string_literal: true

require 'aws-sdk-iam'
require 'aws-sdk-ssm'
require 'json'
require 'uri'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

name = ENV.fetch('IDENTITY_CONTRACT_NAME')
region = ENV.fetch('IDENTITY_CONTRACT_REGION')
account = ENV.fetch('IDENTITY_CONTRACT_ACCOUNT')
updated = ENV.fetch('IDENTITY_CONTRACT_PHASE') == 'update'
iam = Aws::IAM::Client.new(region: region, **AwsIntegration.emulator_options)
ssm = Aws::SSM::Client.new(region: region, **AwsIntegration.emulator_options)
policy_arn = "arn:aws:iam::#{account}:policy/contract/#{name}"
parameter_name = "/#{name}/application/version"

control 'identity-present' do
  title 'IAM and Systems Manager resources match the recipe'
  describe 'the Chef-managed IAM user' do
    subject { iam.get_user(user_name: name).user }
    its('user_name') { should eq name }
    its('path') { should eq '/contract/' }
  end

  describe 'the Chef-managed IAM group' do
    subject { iam.get_group(group_name: name) }
    its('group.path') { should eq '/contract/' }
    its('users') { should contain_exactly(*(updated ? [] : [have_attributes(user_name: name)])) }
  end

  describe 'the group policy attachments' do
    subject { iam.list_attached_group_policies(group_name: name).attached_policies.map(&:policy_arn) }
    it { should contain_exactly(policy_arn) }
  end

  describe 'the Chef-managed IAM role' do
    subject { iam.get_role(role_name: name).role }
    its('path') { should eq '/contract/' }
  end

  describe 'the role trust document' do
    subject do
      document = iam.get_role(role_name: name).role.assume_role_policy_document
      JSON.parse(URI::DEFAULT_PARSER.unescape(document)).fetch('Statement')
    end
    it do
      should eq([{ 'Effect' => 'Allow', 'Principal' => { 'Service' => updated ? 'lambda.amazonaws.com' : 'ec2.amazonaws.com' },
                   'Action' => 'sts:AssumeRole' }])
    end
  end

  describe 'the role policy attachments' do
    subject { iam.list_attached_role_policies(role_name: name).attached_policies.map(&:policy_arn) }
    it { should contain_exactly(*(updated ? [] : [policy_arn])) }
  end

  describe 'the default IAM policy version' do
    subject do
      version = iam.get_policy(policy_arn: policy_arn).policy.default_version_id
      document = iam.get_policy_version(policy_arn: policy_arn, version_id: version).policy_version.document
      JSON.parse(URI::DEFAULT_PARSER.unescape(document)).fetch('Statement')
    end
    it { should eq([{ 'Effect' => 'Allow', 'Action' => updated ? 's3:GetObject' : 's3:ListBucket', 'Resource' => '*' }]) }
  end

  describe 'the Chef-managed Systems Manager parameter' do
    subject { ssm.get_parameter(name: parameter_name, with_decryption: true).parameter }
    its('type') { should eq 'SecureString' }
    it 'matches the decrypted fixture value' do
      expect(subject.value == (updated ? 'second' : 'first')).to eq true
    end
    its('version') { should eq(updated ? 2 : 1) }
  end
end

control 'identity-absent' do
  title 'IAM and Systems Manager resources were removed'
  describe 'the deleted AWS resources' do
    it 'has no IAM user' do
      expect { iam.get_user(user_name: name) }.to raise_error(Aws::IAM::Errors::NoSuchEntity)
    end

    it 'has no IAM group' do
      expect { iam.get_group(group_name: name) }.to raise_error(Aws::IAM::Errors::NoSuchEntity)
    end

    it 'has no IAM role' do
      expect { iam.get_role(role_name: name) }.to raise_error(Aws::IAM::Errors::NoSuchEntity)
    end

    it 'has no IAM policy' do
      expect { iam.get_policy(policy_arn: policy_arn) }.to raise_error(Aws::IAM::Errors::NoSuchEntity)
    end

    it 'has no Systems Manager parameter' do
      expect { ssm.get_parameter(name: parameter_name) }.to raise_error(Aws::SSM::Errors::ParameterNotFound)
    end
  end
end
