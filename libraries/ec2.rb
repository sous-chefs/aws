# frozen_string_literal: true

module AwsCookbook
  module Ec2
    def ec2
      require 'aws-sdk-core'
      require 'aws-sdk-ec2'

      Chef::Log.debug('Initializing the EC2 Client')
      @ec2 ||= create_aws_interface(::Aws::EC2::Client, region: new_resource.region)
    end

    def instance_id
      node['ec2']['instance_id']
    end

    def find_snapshot_id(volume_id = '', find_most_recent = false)
      response = ec2.describe_snapshots(
        filters: [
          { name: 'volume-id', values: [volume_id] },
          { name: 'status', values: ['completed'] },
        ]
      )
      snapshots = if find_most_recent
                    # bring the latest snapshot to the front
                    response.snapshots.sort { |a, b| b[:start_time] <=> a[:start_time] }
                  else
                    response.snapshots.sort { |a, b| a[:start_time] <=> b[:start_time] }
                  end

      raise 'Cannot find snapshot id!' if snapshots.empty?

      Chef::Log.debug("Snapshot ID is #{snapshots.first[:snapshot_id]}")
      snapshots.first[:snapshot_id]
    end

    # determine the AWS region to fallback to for resources
    # which haven't specified a region
    # Priority: ohai data -> us-east-1
    def fallback_region
      # facilitate support for region in resource name
      if node.attribute?('ec2')
        az = node['ec2']['placement_availability_zone']
        region = node['ec2']['region']
        Chef::Log.debug("Using region #{region} from Ohai attributes (AZ: #{az})")
        Chef::Log.debug("Old logic would have used: #{az.split('-').count > 3 ? az.split('-')[0..2].join('-') : az.chop}")
        region
      else
        Chef::Log.debug('Falling back to region us-east-1 as Ohai data and resource defined region not present')
        'us-east-1'
      end
    end

    def stub_aws_responses?
      ENV['AWS_COOKBOOK_STUB_RESPONSES'] == 'true'
    end

    def configured_stub_responses(aws_interface)
      service_name = aws_interface.name.split('::')[-2].downcase.to_sym
      Aws.config.dig(service_name, :stub_responses)
    end

    # setup AWS instance using passed creds, iam profile, or assumed role
    def create_aws_interface(aws_interface, **opts)
      use_fips_endpoint = opts.key?(:use_fips_endpoint) ? opts[:use_fips_endpoint] : false
      aws_interface_opts = { region: opts[:region],
                             http_proxy: ENV['http_proxy'],
                             use_fips_endpoint: use_fips_endpoint }.merge(opts.slice(:http_read_timeout, :retry_limit, :max_attempts))

      if opts[:mock] || stub_aws_responses? # return a mocked interface
        aws_interface_opts[:stub_responses] = configured_stub_responses(aws_interface) || true
      else # return a real interface with credentials setup
        credentials = resource_credentials
        role = new_resource.aws_assume_role_arn
        session = new_resource.aws_role_session_name
        if role.to_s.strip.empty? != session.to_s.strip.empty?
          raise ArgumentError, 'Set aws_assume_role_arn and aws_role_session_name together'
        end

        unless role.to_s.strip.empty?
          sts_options = aws_interface_opts.slice(:region, :http_proxy, :use_fips_endpoint)
          sts_options[:credentials] = credentials if credentials
          credentials = ::Aws::AssumeRoleCredentials.new(
            client: ::Aws::STS::Client.new(sts_options),
            role_arn: role,
            role_session_name: session
          )
        end
        aws_interface_opts[:credentials] = credentials if credentials
      end

      Chef::Log.debug("Initializing #{aws_interface} in #{opts[:region]}")
      aws_interface.new(aws_interface_opts)
    end

    def resource_credentials
      key = new_resource.aws_access_key
      secret = new_resource.aws_secret_access_key
      token = new_resource.aws_session_token
      return if [key, secret, token].all? { |part| part.to_s.strip.empty? }

      if key.to_s.strip.empty? || secret.to_s.strip.empty?
        raise ArgumentError, 'Set aws_access_key and aws_secret_access_key together when supplying credentials'
      end

      ::Aws::Credentials.new(key, secret, token)
    end
  end
end
