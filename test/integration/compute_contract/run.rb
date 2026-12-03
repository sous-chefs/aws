# frozen_string_literal: true

require 'English'
require 'aws-sdk-autoscaling'
require 'aws-sdk-ec2'
require 'aws-sdk-elasticloadbalancing'
require 'aws-sdk-iam'
require 'aws-sdk-kms'
require 'securerandom'
require 'tmpdir'
require_relative '../aws_emulator/harness'

abort 'Usage: run.rb emulator' unless ARGV == ['emulator']

region = 'us-west-2'
zone = "#{region}a"
name = "compute-#{SecureRandom.hex(6)}"
options = { region: region, **AwsIntegration.emulator_options }
ec2 = Aws::EC2::Client.new(**options)
autoscaling = Aws::AutoScaling::Client.new(**options)
elb = Aws::ElasticLoadBalancing::Client.new(**options)
iam = Aws::IAM::Client.new(**options)
cleanup = []

begin
  kms = Aws::KMS::Client.new(**options)
  key = kms.create_key.key_metadata
  cleanup << -> { kms.schedule_key_deletion(key_id: key.key_id, pending_window_in_days: 7) }

  vpc = ec2.create_vpc(cidr_block: '10.22.0.0/16').vpc
  cleanup << -> { ec2.delete_vpc(vpc_id: vpc.vpc_id) }

  subnet = ec2.create_subnet(vpc_id: vpc.vpc_id, cidr_block: '10.22.0.0/24', availability_zone: zone).subnet
  cleanup << -> { ec2.delete_subnet(subnet_id: subnet.subnet_id) }

  gateway = ec2.create_internet_gateway.internet_gateway
  cleanup << -> { ec2.delete_internet_gateway(internet_gateway_id: gateway.internet_gateway_id) }
  ec2.attach_internet_gateway(internet_gateway_id: gateway.internet_gateway_id, vpc_id: vpc.vpc_id)
  cleanup << -> { ec2.detach_internet_gateway(internet_gateway_id: gateway.internet_gateway_id, vpc_id: vpc.vpc_id) }

  # Clean Chef-managed resources even if a converge stops before removing them.
  cleanup << lambda do
    ec2.describe_security_groups(filters: [{ name: 'vpc-id', values: [vpc.vpc_id] }, { name: 'group-name', values: [name] }]).security_groups.each do |group|
      ec2.delete_security_group(group_id: group.group_id)
    end
  end
  cleanup << lambda do
    ec2.describe_network_interfaces(filters: [{ name: 'subnet-id', values: [subnet.subnet_id] }, { name: 'tag:sous-chefs:aws-network-interface', values: [name] }]).network_interfaces.each do |eni|
      ec2.delete_network_interface(network_interface_id: eni.network_interface_id)
    end
  end
  cleanup << lambda do
    ec2.describe_volumes(filters: [{ name: 'tag:Contract', values: [name] }]).volumes.each do |volume|
      ec2.delete_volume(volume_id: volume.volume_id)
    end
  end

  cleanup << lambda do
    ec2.describe_snapshots(owner_ids: ['self'], filters: [{ name: 'tag:Contract', values: [name] }]).snapshots.each do |snapshot|
      ec2.delete_snapshot(snapshot_id: snapshot.snapshot_id)
    end
  end

  image = ec2.describe_images(owners: ['amazon'], filters: [{ name: 'architecture', values: ['x86_64'] }]).images.first
  raise 'No x86_64 Amazon AMI in the emulator' unless image

  instance = ec2.run_instances(image_id: image.image_id, instance_type: 't3.micro', min_count: 1, max_count: 1, subnet_id: subnet.subnet_id).instances.first
  cleanup << lambda do
    ec2.terminate_instances(instance_ids: [instance.instance_id])
    ec2.wait_until(:instance_terminated, instance_ids: [instance.instance_id])
  end
  ec2.wait_until(:instance_running, instance_ids: [instance.instance_id])
  ec2.create_tags(resources: [instance.instance_id], tags: [{ key: 'Name', value: name }])
  primary_eni = ec2.describe_instances(instance_ids: [instance.instance_id]).reservations.first.instances.first.network_interfaces.first

  address = ec2.allocate_address(domain: 'vpc')
  cleanup << lambda do
    association = ec2.describe_addresses(allocation_ids: [address.allocation_id]).addresses.first.association_id
    ec2.disassociate_address(association_id: association) if association
    ec2.release_address(allocation_id: address.allocation_id)
  end

  template = ec2.create_launch_template(
    launch_template_name: name,
    launch_template_data: { image_id: image.image_id, instance_type: 't3.micro' }
  ).launch_template
  cleanup << -> { ec2.delete_launch_template(launch_template_id: template.launch_template_id) }

  autoscaling.create_auto_scaling_group(
    auto_scaling_group_name: name, launch_template: { launch_template_id: template.launch_template_id },
    vpc_zone_identifier: subnet.subnet_id, min_size: 0, max_size: 2, desired_capacity: 0
  )
  cleanup << -> { autoscaling.delete_auto_scaling_group(auto_scaling_group_name: name, force_delete: true) }
  cleanup << -> { ec2.modify_instance_attribute(instance_id: instance.instance_id, disable_api_termination: { value: false }) }
  cleanup << -> { elb.delete_load_balancer(load_balancer_name: name) }

  profile = iam.create_instance_profile(instance_profile_name: name).instance_profile
  cleanup << lambda do
    associations = ec2.describe_iam_instance_profile_associations(filters: [{ name: 'instance-id', values: [instance.instance_id] }]).iam_instance_profile_associations
    associations.each do |association|
      if association.iam_instance_profile.arn == profile.arn
        ec2.disassociate_iam_instance_profile(association_id: association.association_id)
      end
    end
    iam.delete_instance_profile(instance_profile_name: name)
  end

  spare_volume = ec2.create_volume(availability_zone: zone, size: 1, volume_type: 'gp3').volume_id
  cleanup << lambda do
    ec2.delete_volume(volume_id: spare_volume)
  rescue Aws::EC2::Errors::InvalidVolumeNotFound
    nil
  end

  env = {
    'COMPUTE_NAME' => name,
    'COMPUTE_KMS_KEY_ARN' => key.arn,
    'COMPUTE_SPARE_VOLUME' => spare_volume,
    'COMPUTE_REGION' => region,
    'COMPUTE_ZONE' => zone,
    'COMPUTE_VPC' => vpc.vpc_id,
    'COMPUTE_SUBNET' => subnet.subnet_id,
    'COMPUTE_INSTANCE' => instance.instance_id,
    'COMPUTE_PRIMARY_ENI' => primary_eni.network_interface_id,
    'COMPUTE_ADDRESS' => address.public_ip,
    'COMPUTE_PROFILE' => profile.arn,
  }

  Dir.mktmpdir('compute-contract-') do |workspace|
    services = { 'ec2' => :ec2, 'autoscaling' => :autoscaling, 'elasticloadbalancing' => :elasticloadbalancing }
    harness = AwsIntegration::Harness.new(__dir__, File.realpath(workspace), recipe: 'aws_test::compute_contract', emulator: true, service: services, chef_config: File.join(__dir__, 'chef_config.rb'))
    harness.converge(env.merge('COMPUTE_PHASE' => 'configure'))
    harness.verify('compute-configured', env)
    harness.converge(env.merge('COMPUTE_PHASE' => 'configure'), unchanged: true)
    harness.converge(env.merge('COMPUTE_PHASE' => 'deregister'))
    harness.verify('compute-classic-deregistered', env)
    harness.converge(env.merge('COMPUTE_PHASE' => 'deregister'), unchanged: true)
    modify_env = env.merge('COMPUTE_PHASE' => 'modify_ebs')
    harness.converge(modify_env)
    harness.verify('compute-ebs-modified', env)
    harness.converge(modify_env, unchanged: true)
    harness.converge(env.merge('COMPUTE_PHASE' => 'remove'))
    harness.verify('compute-removed', env)
  end
ensure
  failure = $ERROR_INFO
  cleanup_errors = []
  cleanup.reverse_each do |remove|
    remove.call
  rescue Aws::Errors::ServiceError, Aws::Waiters::Errors::WaiterFailed => e
    cleanup_errors << "#{e.class}: #{e.message}"
  end
  unless cleanup_errors.empty?
    message = "Compute fixture cleanup failed:\n#{cleanup_errors.join("\n")}"
    warn message
    raise message unless failure
  end
end
