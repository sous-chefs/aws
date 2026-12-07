# frozen_string_literal: true

require 'aws-sdk-iam'
require 'aws-sdk-sqs'
require 'json'
require 'securerandom'
require 'tmpdir'
require_relative '../aws_emulator/harness'

abort 'Usage: run.rb emulator' unless ARGV == ['emulator']

name = "sous-chefs-lambda-#{SecureRandom.hex(6)}"
options = { region: 'us-west-2', **AwsIntegration.emulator_options }
iam = Aws::IAM::Client.new(**options)
trust = { Version: '2012-10-17', Statement: [{ Effect: 'Allow', Principal: { Service: 'lambda.amazonaws.com' }, Action: 'sts:AssumeRole' }] }
role = iam.create_role(role_name: name, assume_role_policy_document: JSON.generate(trust)).role

sqs = Aws::SQS::Client.new(**options)
queue_url = sqs.create_queue(queue_name: name).queue_url
queue_arn = sqs.get_queue_attributes(queue_url: queue_url, attribute_names: ['QueueArn']).attributes.fetch('QueueArn')
policy = { Version: '2012-10-17', Statement: [{ Effect: 'Allow', Action: %w(sqs:ReceiveMessage sqs:DeleteMessage sqs:GetQueueAttributes), Resource: queue_arn }] }
iam.put_role_policy(role_name: name, policy_name: 'consume-fixture', policy_document: JSON.generate(policy))

Dir.mktmpdir('lambda-contract-') do |workspace|
  fixture = File.expand_path('../../fixtures/cookbooks/aws_test/files/default/lambda-contract.py', __dir__)
  source = File.read(fixture)
  archives = %w(first second layer).to_h do |version|
    index = File.join(workspace, 'index.py')
    File.write(index, source.sub('first', version))
    archive = File.join(workspace, "#{version}.zip")
    raise 'Unable to build Lambda fixture ZIP' unless system('zip', '-q', '-j', '-X', archive, index)

    [version, archive]
  end
  env = {
    'LAMBDA_CONTRACT_NAME' => name,
    'LAMBDA_CONTRACT_ROLE' => role.arn,
    'LAMBDA_CONTRACT_QUEUE' => queue_arn,
    'LAMBDA_CONTRACT_LAYER' => archives.fetch('layer'),
  }
  harness = AwsIntegration::Harness.new(__dir__, File.realpath(workspace), recipe: 'aws_test::lambda_contract', emulator: true, service: 'lambda')
  begin
    %w(create update).each do |phase|
      code = phase == 'create' ? 'first' : 'second'
      current = env.merge('LAMBDA_CONTRACT_PHASE' => phase, 'LAMBDA_CONTRACT_CODE' => archives.fetch(code))
      harness.converge(current)
      harness.converge(current.merge('LAMBDA_CONTRACT_REPEAT' => 'true'), unchanged: true)
      harness.verify('lambda-deployed', current)
    end
  ensure
    removed = env.merge('LAMBDA_CONTRACT_PHASE' => 'delete', 'LAMBDA_CONTRACT_CODE' => archives.fetch('second'))
    harness.converge(removed)
  end
  harness.converge(removed, unchanged: true)
  harness.verify('lambda-deleted', removed)
end

iam.delete_role_policy(role_name: name, policy_name: 'consume-fixture')
iam.delete_role(role_name: name)
sqs.delete_queue(queue_url: queue_url)
