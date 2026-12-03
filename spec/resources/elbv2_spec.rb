# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-elasticloadbalancingv2'

describe 'ELBv2 resources' do
  platform 'ubuntu', '24.04'
  step_into :aws_elbv2_load_balancer, :aws_elbv2_target_group, :aws_elbv2_listener

  let(:client) { Aws::ElasticLoadBalancingV2::Client.new(region: 'us-west-2', stub_responses: true) }
  let(:load_balancer_arn) { 'arn:aws:elasticloadbalancing:us-west-2:123456789012:loadbalancer/net/example/123' }
  let(:target_group_arn) { 'arn:aws:elasticloadbalancing:us-west-2:123456789012:targetgroup/example/456' }
  let(:operations) { client.api_requests.map { |entry| entry[:operation_name] } }

  before do
    stubbed_client = client
    allow(Aws::ElasticLoadBalancingV2::Client).to receive(:new).and_return(stubbed_client)
  end

  it 'creates a network load balancer with the declared subnets and scheme' do
    client.stub_responses(:describe_load_balancers, 'LoadBalancerNotFound')

    chef_runner_instance.converge_block do
      aws_elbv2_load_balancer 'example' do
        type 'network'
        scheme 'internal'
        subnets %w(subnet-a subnet-b)
      end
    end

    expect(operations).to eq(%i(describe_load_balancers create_load_balancer))
    expect(client.api_requests.last[:params]).to include(type: 'network', scheme: 'internal', subnets: %w(subnet-a subnet-b))
  end

  it 'rejects changing the load balancer type without deleting it' do
    client.stub_responses(:describe_load_balancers, load_balancers: [{ type: 'application', load_balancer_arn: load_balancer_arn }])

    expect do
      chef_runner_instance.converge_block do
        aws_elbv2_load_balancer 'example' do
          type 'network'
          subnets %w(subnet-a subnet-b)
        end
      end
    end.to raise_error(ArgumentError, /Cannot change the type or scheme/)

    expect(operations).to eq([:describe_load_balancers])
  end

  it 'preserves target registrations when targets are omitted' do
    client.stub_responses(:describe_target_groups, target_groups: [{
                            target_group_arn: target_group_arn,
                            protocol: 'HTTP', port: 80, vpc_id: 'vpc-example', target_type: 'instance'
                          }])

    chef_runner_instance.converge_block do
      aws_elbv2_target_group 'example' do
        protocol 'HTTP'
        port 80
        vpc_id 'vpc-example'
      end
    end

    expect(operations).to eq([:describe_target_groups])
  end

  it 'changes the target group on an existing listener without recreating it' do
    client.stub_responses(:describe_load_balancers, load_balancers: [{ load_balancer_arn: load_balancer_arn }])
    client.stub_responses(:describe_target_groups, target_groups: [{ target_group_arn: target_group_arn }])
    client.stub_responses(:describe_listeners, listeners: [{
                            listener_arn: 'listener-arn', protocol: 'TCP', port: 443,
                            default_actions: [{ type: 'forward', target_group_arn: 'old-target' }]
                          }])

    chef_runner_instance.converge_block do
      aws_elbv2_listener 'example' do
        load_balancer_name 'example'
        target_group_name 'example'
        protocol 'TCP'
        port 443
      end
    end

    expect(operations).to eq(%i(describe_load_balancers describe_target_groups describe_listeners modify_listener))
    expect(client.api_requests.last[:params][:default_actions]).to eq([{ type: 'forward', target_group_arn: target_group_arn }])
  end

  it 'requires an SSL policy before upgrading a plaintext listener to TLS' do
    client.stub_responses(:describe_load_balancers, load_balancers: [{ load_balancer_arn: load_balancer_arn }])
    client.stub_responses(:describe_target_groups, target_groups: [{ target_group_arn: target_group_arn }])
    client.stub_responses(:describe_listeners, listeners: [{ protocol: 'TCP', port: 443 }])

    expect do
      chef_runner_instance.converge_block do
        aws_elbv2_listener 'example' do
          load_balancer_name 'example'
          target_group_name 'example'
          protocol 'TLS'
          port 443
          certificate_arn 'arn:aws:acm:us-west-2:123456789012:certificate/example'
        end
      end
    end.to raise_error(ArgumentError, /requires ssl_policy/)
    expect(operations).to eq(%i(describe_load_balancers describe_target_groups describe_listeners))
  end
end
