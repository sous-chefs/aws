# frozen_string_literal: true

require 'aws-sdk-elasticloadbalancingv2'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

prefix = ENV.fetch('ELBV2_PREFIX')
phase = ENV.fetch('ELBV2_PHASE')
subnets = ENV.fetch('ELBV2_SUBNETS').split(',')
client = Aws::ElasticLoadBalancingV2::Client.new(region: ENV.fetch('ELBV2_REGION'), **AwsIntegration.emulator_options)

control 'elbv2-lifecycle' do
  { 'application' => 'HTTP', 'network' => 'TCP' }.each do |type, protocol|
    name = "#{prefix}-#{type}"
    if phase == 'delete'
      describe "deleted load balancer #{name}" do
        it 'is absent' do
          expect { client.describe_load_balancers(names: [name]) }.to raise_error(Aws::ElasticLoadBalancingV2::Errors::LoadBalancerNotFound)
        end
      end
      [name, "#{name}-b"].each do |group|
        describe "deleted target group #{group}" do
          it 'is absent' do
            expect { client.describe_target_groups(names: [group]) }.to raise_error(Aws::ElasticLoadBalancingV2::Errors::TargetGroupNotFound)
          end
        end
      end
    elsif phase == 'detach'
      describe "removed listener for #{name}" do
        subject do
          lb = client.describe_load_balancers(names: [name]).load_balancers.first
          client.describe_listeners(load_balancer_arn: lb.load_balancer_arn).listeners
        end
        it { should be_empty }
      end
    else
      lb = client.describe_load_balancers(names: [name]).load_balancers.first
      group = client.describe_target_groups(names: [name]).target_groups.first
      destination = phase == 'create' ? group : client.describe_target_groups(names: ["#{name}-b"]).target_groups.first
      listener = client.describe_listeners(load_balancer_arn: lb.load_balancer_arn).listeners.first
      describe "load balancer #{name}" do
        subject { lb }
        its('type') { should eq type }
        its('scheme') { should eq 'internal' }
        it 'uses both fixture subnets' do
          expect(lb.availability_zones.map(&:subnet_id)).to match_array subnets
        end
      end
      describe "target group #{name}" do
        subject { group }
        its('protocol') { should eq protocol }
        its('health_check_interval_seconds') { should eq(phase == 'create' ? 30 : 10) }
        if type == 'application'
          its('matcher.http_code') { should eq(phase == 'create' ? '200' : '200-299') }
        end
        it 'contains the configured live target' do
          targets = client.describe_target_health(target_group_arn: group.target_group_arn).target_health_descriptions
          ids = targets.reject { |entry| entry.target_health.state == 'draining' }.map { |entry| entry.target.id }
          expect(ids).to eq([phase == 'create' ? '10.84.0.10' : '10.84.0.11'])
        end
      end
      [lb.load_balancer_arn, group.target_group_arn].each do |arn|
        describe "tags for #{arn}" do
          subject { client.describe_tags(resource_arns: [arn]).tag_descriptions.first.tags.to_h { |tag| [tag.key, tag.value] } }
          its(['Suite']) { should eq phase }
        end
      end
      describe "listener for #{name}" do
        subject { listener }
        its('protocol') { should eq protocol }
        its('port') { should eq 8080 }
        it 'forwards to the configured target group' do
          action = listener.default_actions.first
          destinations = action.forward_config&.target_groups&.map(&:target_group_arn) || [action.target_group_arn]
          expect(destinations).to eq([destination.target_group_arn])
        end
      end
    end
  end
end
