# frozen_string_literal: true

name = ENV.fetch('COMPUTE_NAME')
aws_region = ENV.fetch('COMPUTE_REGION')
zone = ENV.fetch('COMPUTE_ZONE')
instance = ENV.fetch('COMPUTE_INSTANCE')
subnet = ENV.fetch('COMPUTE_SUBNET')
removing = ENV.fetch('COMPUTE_PHASE') == 'remove'

# The test host supplies a synthetic interface name for the fixture's primary ENI.
node.override['network']['interfaces']['contract0']['addresses'] = { '02:00:00:00:00:01' => { 'family' => 'lladdr' } }

aws_security_group name do
  region aws_region
  vpc_id ENV.fetch('COMPUTE_VPC')
  ip_permissions [{ ip_protocol: 'tcp', from_port: 443, to_port: 443, ip_ranges: [{ cidr_ip: '10.22.0.0/16' }] }]
  tags [{ key: 'Contract', value: name }]
  action :create
  not_if { removing }
end

aws_network_interface name do
  region aws_region
  subnet_id subnet
  instance_id instance
  device_index 1
  description 'Chef emulator contract'
  action(removing ? [:detach, :delete] : [:create, :attach])
end

aws_ebs_volume name do
  region aws_region
  availability_zone zone
  size 2
  volume_type 'gp2'
  encrypted true
  kms_key_id ENV.fetch('COMPUTE_KMS_KEY_ARN')
  device '/dev/sdf'
  timeout 15
  tags('Contract' => name)
  action(removing ? [:snapshot, :detach] : [:create, :attach])
end

if removing
  aws_ebs_volume 'delete fixture volume by ID' do
    region aws_region
    volume_id ENV.fetch('COMPUTE_SPARE_VOLUME')
    timeout 15
    action :delete
  end
end

if ENV.fetch('COMPUTE_PHASE') == 'modify_ebs'
  aws_ebs_volume 'modify fixture volume by ID' do
    region aws_region
    volume_id ENV.fetch('COMPUTE_SPARE_VOLUME')
    size 2
    piops 3500
    throughput 150
    timeout 90
    action :modify
  end
end

aws_elastic_ip ENV.fetch('COMPUTE_ADDRESS') do
  region aws_region
  timeout 15
  action(removing ? :disassociate : :associate)
end

aws_secondary_ip name do
  region aws_region
  interface 'contract0'
  ip '10.22.0.50'
  timeout 15
  action(removing ? :unassign : :assign)
end

aws_instance_monitoring name do
  region aws_region
  action(removing ? :disable : :enable)
end

aws_instance_term_protection name do
  region aws_region
  action(removing ? :disable : :enable)
end

aws_instance_role name do
  region aws_region
  profile_arn ENV.fetch('COMPUTE_PROFILE')
  action :associate
  not_if { removing }
end

aws_resource_tag instance do
  region aws_region
  tags('Contract' => name)
  action(removing ? :remove : :update)
end

aws_elastic_lb name do
  region aws_region
  scheme 'internal'
  target_instance_id instance
  subnets [subnet]
  listeners [{ protocol: 'HTTP', load_balancer_port: 80, instance_protocol: 'HTTP', instance_port: 8080 }]
  case ENV.fetch('COMPUTE_PHASE')
  when 'deregister', 'modify_ebs'
    action :deregister
  when 'remove'
    action :delete
  else
    action [:create, :register]
  end
end

aws_autoscaling name do
  region aws_region
  asg_name name
  action(removing ? :detach_instance : :attach_instance)
end
