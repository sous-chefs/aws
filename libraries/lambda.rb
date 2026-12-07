# frozen_string_literal: true

require 'digest'

module AwsCookbook
  module Lambda
    include AwsCookbook::Ec2

    def lambda_client
      require 'aws-sdk-lambda'
      @lambda_client ||= create_aws_interface(::Aws::Lambda::Client, region: new_resource.region)
    end

    def lambda_zip
      bytes = File.binread(new_resource.zip_path)
      [bytes, Digest::SHA256.base64digest(bytes)]
    end
  end
end
