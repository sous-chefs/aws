# frozen_string_literal: true

require 'English'
require 'aws-sdk-ec2'
require 'securerandom'
require 'tmpdir'
require_relative '../aws_emulator/harness'

abort 'Usage: run.rb emulator' unless ARGV == ['emulator']

region = 'us-west-2'
ec2 = Aws::EC2::Client.new(region: region, **AwsIntegration.emulator_options)
vpc = ec2.create_vpc(cidr_block: '10.84.0.0/16').vpc
subnets = []
begin
  %w(a b).each_with_index do |zone, index|
    subnets << ec2.create_subnet(vpc_id: vpc.vpc_id, cidr_block: "10.84.#{index}.0/24", availability_zone: "#{region}#{zone}").subnet.subnet_id
  end
  env = {
    'ELBV2_PREFIX' => "elbv2-#{SecureRandom.hex(6)}",
    'ELBV2_REGION' => region,
    'ELBV2_VPC' => vpc.vpc_id,
    'ELBV2_SUBNETS' => subnets.join(','),
  }
  Dir.mktmpdir('elbv2-contract-') do |workspace|
    services = { 'elasticloadbalancingv2' => :elasticloadbalancingv2 }
    harness = AwsIntegration::Harness.new(__dir__, File.realpath(workspace), recipe: 'aws_test::elbv2_contract', emulator: true, service: services)
    %w(create update detach delete).each do |phase|
      phase_env = env.merge('ELBV2_PHASE' => phase)
      harness.converge(phase_env)
      harness.verify('elbv2-lifecycle', phase_env)
      harness.converge(phase_env, unchanged: true)
    end
  end
ensure
  # The shared runner stops the isolated emulator if a converge fails.
  failure = $ERROR_INFO
  begin
    subnets.reverse_each { |subnet| ec2.delete_subnet(subnet_id: subnet) }
    ec2.delete_vpc(vpc_id: vpc.vpc_id)
  rescue Aws::EC2::Errors::DependencyViolation
    raise unless failure
  end
end
