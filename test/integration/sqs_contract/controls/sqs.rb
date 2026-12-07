# frozen_string_literal: true

require 'aws-sdk-sqs'
require 'json'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

prefix = ENV.fetch('SQS_CONTRACT_PREFIX')
phase = ENV.fetch('SQS_CONTRACT_PHASE')
sqs = Aws::SQS::Client.new(region: 'us-west-2', **AwsIntegration.emulator_options)

control 'sqs-lifecycle' do
  [prefix, "#{prefix}.fifo"].each do |name|
    dead_letter = name.sub(/(?:\.fifo)?\z/) { |suffix| "-dlq#{suffix}" }
    if phase == 'delete'
      [name, dead_letter].each do |queue|
        describe queue do
          subject do
            sqs.get_queue_url(queue_name: queue)
          rescue Aws::SQS::Errors::QueueDoesNotExist, Aws::SQS::Errors::NonExistentQueue
            nil
          end
          it { should be_nil }
        end
      end
    else
      queue_url = sqs.get_queue_url(queue_name: name).queue_url
      attributes = sqs.get_queue_attributes(queue_url: queue_url, attribute_names: ['All']).attributes
      tags = sqs.list_queue_tags(queue_url: queue_url).tags || {}
      if phase == 'reset'
        describe attributes['Policy'].to_s do
          it { should be_empty }
        end
        describe tags do
          it { should be_empty }
        end
      else
        statement = JSON.parse(attributes.fetch('Policy')).fetch('Statement').first
        describe statement do
          its(['Resource']) { should eq attributes.fetch('QueueArn') }
          its(['Action']) { should eq(phase == 'create' ? 'sqs:SendMessage' : 'sqs:GetQueueAttributes') }
        end
        describe tags do
          it { should eq(phase == 'create' ? { 'Suite' => 'sqs', 'Initial' => 'yes' } : { 'Suite' => 'updated' }) }
        end
      end
      dead_letter_url = sqs.get_queue_url(queue_name: dead_letter).queue_url
      dead_letter_attributes = sqs.get_queue_attributes(queue_url: dead_letter_url, attribute_names: ['All']).attributes
      allow_policy = JSON.parse(dead_letter_attributes.fetch('RedriveAllowPolicy', '{"redrivePermission":"allowAll"}'))
      describe "redrive allow policy for #{dead_letter}" do
        subject { allow_policy }
        its(['redrivePermission']) { should eq(%w(create reset).include?(phase) ? 'allowAll' : 'byQueue') }
        unless %w(create reset).include?(phase)
          its(['sourceQueueArns']) { should eq [attributes.fetch('QueueArn')] }
        end
      end
      if phase == 'reset'
        describe attributes['RedrivePolicy'].to_s do
          it { should be_empty }
        end
      else
        describe "redrive policy for #{name}" do
          subject { JSON.parse(attributes.fetch('RedrivePolicy')) }
          its(['deadLetterTargetArn']) { should eq dead_letter_attributes.fetch('QueueArn') }
          it 'has the expected receive count' do
            expect(subject.fetch('maxReceiveCount').to_i).to eq(phase == 'create' ? 4 : 6)
          end
        end
      end
      describe name do
        subject { attributes }
        its(['VisibilityTimeout']) { should eq(phase == 'create' ? '45' : '90') }
        its(['SqsManagedSseEnabled']) { should eq(%w(create reencrypt).include?(phase) ? 'true' : 'false') }
        if %w(update preserve).include?(phase)
          its(['KmsMasterKeyId']) { should eq 'alias/aws/sqs' }
          its(['KmsDataKeyReusePeriodSeconds']) { should eq '180' }
        else
          its(['KmsMasterKeyId']) { should be_nil }
        end
        its(['DelaySeconds']) { should eq '1' }
        its(['MessageRetentionPeriod']) { should eq '86400' }
        its(['MaximumMessageSize']) { should eq '32768' }
        its(['ReceiveMessageWaitTimeSeconds']) { should eq '5' }
        if name.end_with?('.fifo')
          its(['FifoQueue']) { should eq 'true' }
          its(['ContentBasedDeduplication']) { should eq(phase == 'create' ? 'true' : 'false') }
          its(['DeduplicationScope']) { should eq(phase == 'create' ? 'queue' : 'messageGroup') }
          its(['FifoThroughputLimit']) { should eq(phase == 'create' ? 'perQueue' : 'perMessageGroupId') }
        end
      end
    end
  end
end
