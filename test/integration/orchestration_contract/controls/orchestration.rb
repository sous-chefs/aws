# frozen_string_literal: true

require 'aws-sdk-cloudformation'
require 'aws-sdk-cloudwatch'
require 'aws-sdk-kinesis'
require 'aws-sdk-route53'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

prefix = ENV.fetch('ORCHESTRATION_CONTRACT_PREFIX')
zone_name = "#{prefix}.example.com."
record_name = "www.#{zone_name}"
options = { region: ENV.fetch('ORCHESTRATION_CONTRACT_REGION'), **AwsIntegration.emulator_options }
cloudformation = Aws::CloudFormation::Client.new(**options)
cloudwatch = Aws::CloudWatch::Client.new(**options)
kinesis = Aws::Kinesis::Client.new(**options)
route53 = Aws::Route53::Client.new(**options)

control 'orchestration-created' do
  describe 'the Chef-managed CloudFormation stack' do
    subject { cloudformation.describe_stacks(stack_name: prefix).stacks.first }
    its('stack_status') { should eq 'CREATE_COMPLETE' }
    its('outputs') { should include(have_attributes(output_key: 'Environment', output_value: 'integration')) }
  end

  describe 'the Chef-managed CloudWatch alarm' do
    subject { cloudwatch.describe_alarms(alarm_names: [prefix]).metric_alarms.first }
    its('namespace') { should eq 'SousChefs/Integration' }
    its('threshold') { should eq 10 }
  end

  describe 'the Chef-managed Kinesis stream' do
    subject { kinesis.describe_stream(stream_name: prefix).stream_description }
    its('stream_status') { should eq 'ACTIVE' }
    its('shards.length') { should eq 2 }
  end

  zone = route53.list_hosted_zones_by_name(dns_name: zone_name).hosted_zones.find { |candidate| candidate.name == zone_name }
  describe 'the Chef-managed Route 53 hosted zone' do
    subject { zone }
    its('config.comment') { should eq 'Sous Chefs emulator integration' }
    its('config.private_zone') { should eq false }
  end

  describe 'the Chef-managed Route 53 record' do
    subject do
      route53.list_resource_record_sets(hosted_zone_id: zone.id).resource_record_sets.find do |record|
        record.name == record_name && record.type == 'A'
      end
    end
    its('ttl') { should eq 60 }
    its('resource_records') { should contain_exactly(have_attributes(value: '192.0.2.10')) }
  end
end

control 'orchestration-deleted' do
  describe 'the CloudFormation stack' do
    subject { cloudformation.list_stacks.stack_summaries.find { |stack| stack.stack_name == prefix && stack.stack_status != 'DELETE_COMPLETE' } }
    it { should be_nil }
  end

  describe 'the CloudWatch alarm' do
    subject { cloudwatch.describe_alarms(alarm_names: [prefix]).metric_alarms }
    it { should be_empty }
  end

  describe 'the Kinesis stream' do
    it 'is absent' do
      expect { kinesis.describe_stream(stream_name: prefix) }.to raise_error(Aws::Kinesis::Errors::ResourceNotFoundException)
    end
  end

  describe 'the Route 53 hosted zone' do
    subject { route53.list_hosted_zones_by_name(dns_name: zone_name).hosted_zones.map(&:name) }
    it { should_not include zone_name }
  end
end
