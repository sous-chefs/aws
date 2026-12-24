# frozen_string_literal: true

provides :aws_cloudformation_stack
unified_mode true

use '_partial/_aws_common'

property :stack_name, String, name_property: true
# location of the template body, located in the "files" cookbook dir
property :template_source, String
property :template_body, String, sensitive: true
property :template_url, String, sensitive: true
property :template_sha256, String, regex: /\A[0-9a-fA-F]{64}\z/
property :parameters, Array, default: []
property :disable_rollback, [true, false], default: false
property :iam_capability, [true, false], default: false
property :named_iam_capability, [true, false], default: false
property :stack_policy_body, String

include AwsCookbook::Ec2 # needed for aws_region helper

action :create do
  template = stack_template
  stack = current_stack
  if stack
    # only update if stack changed
    if template_changed?(template) || parameters_changed?(stack)
      converge_by("update stack #{new_resource.stack_name}") do
        options = build_cfn_options(template)
        options.delete(:disable_rollback)
        cfn.update_stack(options)
      end
    end
  else
    converge_by("create stack #{new_resource.stack_name}") do
      options = build_cfn_options(template)
      cfn.create_stack(options)
    end
  end
end

action :delete do
  if current_stack
    converge_by("delete stack #{new_resource.stack_name}") do
      cfn.delete_stack(stack_name: new_resource.stack_name)
    end
  end
end

action_class do
  include AwsCookbook::Ec2

  require 'digest'
  require 'uri'

  def cfn
    require 'aws-sdk-cloudformation'

    Chef::Log.debug('Initializing the CloudFormation Client')
    @cfn ||= create_aws_interface(::Aws::CloudFormation::Client, region: new_resource.region)
  end

  def stack_template
    source = new_resource.template_source
    body = new_resource.template_body
    url = new_resource.template_url
    unless [source, body, url].compact.size == 1
      raise ArgumentError, 'Specify exactly one of template_source, template_body or template_url'
    end

    if url
      uri = ::URI.parse(url)
      raise ArgumentError, 'Provide an HTTPS template URL without embedded credentials' unless uri.is_a?(::URI::HTTPS) && uri.host && !uri.userinfo
      raise ArgumentError, 'Set template_sha256 with template_url for change detection' unless new_resource.template_sha256
      return { template_url: url }
    end

    raise ArgumentError, 'Only template_url accepts template_sha256' if new_resource.template_sha256
    if source
      cookbook = run_context.cookbook_collection[new_resource.cookbook_name]
      path = cookbook.preferred_filename_on_disk_location(run_context.node, :files, source)
      raise "Cannot find #{source} in cookbook!" unless path

      body = ::File.read(path)
    end
    raise ArgumentError, 'Template body cannot be empty' if body.strip.empty?

    { template_body: body }
  rescue ::URI::InvalidURIError
    raise ArgumentError, 'Invalid template URL'
  end

  def build_cfn_options(template)
    options = {
      stack_name: new_resource.stack_name,
      parameters: new_resource.parameters,
      disable_rollback: new_resource.disable_rollback,
      capabilities: [],
    }
    options[:stack_policy_body] = new_resource.stack_policy_body unless new_resource.stack_policy_body.nil?
    options[:capabilities] << 'CAPABILITY_IAM' if new_resource.iam_capability
    options[:capabilities] << 'CAPABILITY_NAMED_IAM' if new_resource.named_iam_capability
    options.merge(template)
  end

  def template_changed?(template)
    current = cfn.get_template(stack_name: new_resource.stack_name, template_stage: 'Original').template_body
    return current != template[:template_body] unless template[:template_url]

    ::Digest::SHA256.hexdigest(current) != new_resource.template_sha256.downcase
  end

  def parameters_changed?(stack)
    current = stack.parameters.to_h { |parameter| [parameter.parameter_key, parameter.parameter_value] }
    new_resource.parameters.any? do |parameter|
      next false if parameter[:use_previous_value]

      key = parameter[:parameter_key]
      !current.key?(key) || current[key] != parameter[:parameter_value]
    end
  end

  def current_stack
    cfn.describe_stacks(stack_name: new_resource.stack_name).stacks.first
  rescue ::Aws::CloudFormation::Errors::ValidationError => e
    raise unless e.message.match?(/Stack .* does not exist/i)

    nil
  end
end
