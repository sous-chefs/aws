# frozen_string_literal: true

if ENV['S3_CONTRACT_FORBID_DOWNLOAD'] == '1'
  require 'chef/http'

  module RejectRepeatedS3Download
    def streaming_request(path, *args, &block)
      reject_presigned_download(path)
      super
    end

    def streaming_request_with_progress(path, *args, &block)
      reject_presigned_download(path)
      super
    end

    private

    def reject_presigned_download(path)
      raise 'Repeat converge attempted a presigned object GET' if path.to_s.include?('X-Amz-Signature=')
    end
  end

  Chef::HTTP.prepend(RejectRepeatedS3Download)
end
