# frozen_string_literal: true

ENV['AWS_COOKBOOK_STUB_RESPONSES'] = 'true'

require 'aws-sdk-s3'

Aws.config.update(
  s3: {
    stub_responses: {
      list_objects_v2: { contents: [{ key: 'production/nested/app.conf', size: 14 }] },
      get_object: { body: 'application=on' },
    },
  }
)

aws_s3_directory '/tmp/aws-s3-directory-fixture' do
  bucket 'application-config'
  prefix 'production'
  region 'eu-west-2'
end
