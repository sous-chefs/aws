# frozen_string_literal: true

prefix = ENV.fetch('ELBV2_PREFIX')
aws_region = ENV.fetch('ELBV2_REGION')
vpc = ENV.fetch('ELBV2_VPC')
fixture_subnets = ENV.fetch('ELBV2_SUBNETS').split(',')
phase = ENV.fetch('ELBV2_PHASE')

{ 'application' => 'HTTP', 'network' => 'TCP' }.each do |kind, transport|
  name = "#{prefix}-#{kind}"
  backup = "#{name}-b"
  if %w(detach delete).include?(phase)
    aws_elbv2_listener name do
      region aws_region
      load_balancer_name name
      port 8080
      action :delete
    end
    next if phase == 'detach'

    aws_elbv2_load_balancer name do
      region aws_region
      action :delete
    end
    [name, backup].each do |group|
      aws_elbv2_target_group group do
        region aws_region
        action :delete
      end
    end
    next
  end

  aws_elbv2_load_balancer name do
    region aws_region
    type kind
    scheme 'internal'
    subnets fixture_subnets
    tags('Suite' => phase)
  end

  checks = { health_check_interval_seconds: phase == 'create' ? 30 : 10 }
  checks[:matcher] = { http_code: phase == 'create' ? '200' : '200-299' } if kind == 'application'
  aws_elbv2_target_group name do
    region aws_region
    protocol transport
    port 8080
    vpc_id vpc
    target_type 'ip'
    health_check checks
    targets [{ id: phase == 'create' ? '10.84.0.10' : '10.84.0.11' }]
    tags('Suite' => phase)
  end

  if phase == 'update'
    aws_elbv2_target_group backup do
      region aws_region
      protocol transport
      port 8080
      vpc_id vpc
      target_type 'ip'
    end
  end

  aws_elbv2_listener name do
    region aws_region
    load_balancer_name name
    target_group_name phase == 'create' ? name : backup
    port 8080
    protocol transport
  end
end
