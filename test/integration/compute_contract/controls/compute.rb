# frozen_string_literal: true

require 'aws-sdk-autoscaling'
require 'aws-sdk-ec2'
require 'aws-sdk-elasticloadbalancing'
require ENV.fetch('AWS_INTEGRATION_HARNESS')

name = ENV.fetch('COMPUTE_NAME')
instance_id = ENV.fetch('COMPUTE_INSTANCE')
options = { region: ENV.fetch('COMPUTE_REGION'), **AwsIntegration.emulator_options }
ec2 = Aws::EC2::Client.new(**options)
autoscaling = Aws::AutoScaling::Client.new(**options)
elb = Aws::ElasticLoadBalancing::Client.new(**options)

instance = -> { ec2.describe_instances(instance_ids: [instance_id]).reservations.first.instances.first }
interfaces = -> { ec2.describe_network_interfaces(filters: [{ name: 'tag:sous-chefs:aws-network-interface', values: [name] }]).network_interfaces }
private_ips = -> { ec2.describe_network_interfaces(network_interface_ids: [ENV.fetch('COMPUTE_PRIMARY_ENI')]).network_interfaces.first.private_ip_addresses.map(&:private_ip_address) }
address = -> { ec2.describe_addresses(public_ips: [ENV.fetch('COMPUTE_ADDRESS')]).addresses.first }
protection = -> { ec2.describe_instance_attribute(instance_id: instance_id, attribute: 'disableApiTermination').disable_api_termination.value }
volumes = -> { ec2.describe_volumes(filters: [{ name: 'tag:Contract', values: [name] }]).volumes }
load_balancers = -> { elb.describe_load_balancers.load_balancer_descriptions.select { |lb| lb.load_balancer_name == name } }
group = -> { autoscaling.describe_auto_scaling_groups(auto_scaling_group_names: [name]).auto_scaling_groups.first }

control 'compute-configured' do
  title 'Chef configures EC2, Auto Scaling and Classic ELB'

  describe 'security group' do
    subject { ec2.describe_security_groups(filters: [{ name: 'vpc-id', values: [ENV.fetch('COMPUTE_VPC')] }, { name: 'group-name', values: [name] }]).security_groups.first }
    its('tags') { should include(have_attributes(key: 'Contract', value: name)) }
    its('ip_permissions') { should include(have_attributes(ip_protocol: 'tcp', from_port: 443, to_port: 443, ip_ranges: [have_attributes(cidr_ip: '10.22.0.0/16')])) }
  end

  describe 'managed network interface attachment' do
    subject { interfaces.call.map(&:attachment) }
    it { should contain_exactly(have_attributes(instance_id: instance_id, device_index: 1, status: 'attached')) }
  end

  describe 'attached EBS volume encrypted with the fixture KMS key' do
    subject { volumes.call.first }
    its('size') { should eq 2 }
    its('encrypted') { should eq true }
    its('kms_key_id') { should eq ENV.fetch('COMPUTE_KMS_KEY_ARN') }
    its('attachments') { should contain_exactly(have_attributes(instance_id: instance_id, device: '/dev/sdf', state: 'attached')) }
  end

  describe 'Elastic IP association' do
    subject { address.call.instance_id }
    it { should eq instance_id }
  end

  describe 'secondary IP assignment' do
    subject { private_ips.call }
    it { should include '10.22.0.50' }
  end

  describe 'instance state' do
    subject { instance.call }
    its('monitoring.state') { should eq 'enabled' }
    its('tags') { should include(have_attributes(key: 'Contract', value: name)) }
  end

  describe 'instance termination protection' do
    subject { protection.call }
    it { should eq true }
  end

  describe 'instance profile association' do
    subject { ec2.describe_iam_instance_profile_associations(filters: [{ name: 'instance-id', values: [instance_id] }]).iam_instance_profile_associations.map { |association| association.iam_instance_profile.arn } }
    it { should contain_exactly ENV.fetch('COMPUTE_PROFILE') }
  end

  describe 'Classic Load Balancer' do
    subject { load_balancers.call.first }
    its('scheme') { should eq 'internal' }
    its('instances') { should contain_exactly(have_attributes(instance_id: instance_id)) }
    its('subnets') { should contain_exactly ENV.fetch('COMPUTE_SUBNET') }
  end

  describe 'Auto Scaling group membership' do
    subject { group.call.instances }
    it { should contain_exactly(have_attributes(instance_id: instance_id, lifecycle_state: 'InService')) }
  end
end

control 'compute-classic-deregistered' do
  describe 'Classic Load Balancer without registered instances' do
    subject { load_balancers.call.first }
    its('instances') { should be_empty }
  end
end

control 'compute-ebs-modified' do
  describe 'EBS volume modified in place' do
    subject { ec2.describe_volumes(volume_ids: [ENV.fetch('COMPUTE_SPARE_VOLUME')]).volumes.first }
    its('size') { should eq 2 }
    its('iops') { should eq 3500 }
    its('throughput') { should eq 150 }
  end
end

control 'compute-removed' do
  describe 'snapshot tagged at creation' do
    subject { ec2.describe_snapshots(owner_ids: ['self'], filters: [{ name: 'tag:Contract', values: [name] }]).snapshots }
    it { should contain_exactly(have_attributes(volume_id: volumes.call.first.volume_id)) }
  end

  describe 'EBS volume selected by ID' do
    it 'is absent' do
      expect { ec2.describe_volumes(volume_ids: [ENV.fetch('COMPUTE_SPARE_VOLUME')]) }.to raise_error(Aws::EC2::Errors::InvalidVolumeNotFound)
    end
  end

  title 'Chef removes compute attachments and disables instance settings'

  describe 'managed network interface' do
    subject { interfaces.call }
    it { should be_empty }
  end

  describe 'detached EBS volume' do
    subject { volumes.call.first }
    its('state') { should eq 'available' }
    its('attachments') { should be_empty }
  end

  describe 'Elastic IP association' do
    subject { address.call.instance_id }
    it { should be_nil }
  end

  describe 'secondary IP assignment' do
    subject { private_ips.call }
    it { should_not include '10.22.0.50' }
  end

  describe 'instance state' do
    subject { instance.call }
    its('monitoring.state') { should eq 'disabled' }
    its('tags') { should_not include(have_attributes(key: 'Contract', value: name)) }
    its('tags') { should include(have_attributes(key: 'Name', value: name)) }
  end

  describe 'instance termination protection' do
    subject { protection.call }
    it { should eq false }
  end

  describe 'Classic Load Balancer' do
    subject { load_balancers.call }
    it { should be_empty }
  end

  describe 'Auto Scaling group membership' do
    subject { group.call.instances }
    it { should be_empty }
  end
end
