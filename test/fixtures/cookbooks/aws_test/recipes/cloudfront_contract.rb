# frozen_string_literal: true

phase = ENV.fetch('CLOUDFRONT_CONTRACT_PHASE')
name = ENV.fetch('CLOUDFRONT_CONTRACT_NAME')

aws_cloudfront_distribution name do
  if phase == 'delete'
    action :delete
  else
    config = {
      comment: name,
      enabled: true,
      origins: {
        quantity: 1,
        items: [{
          id: 'website',
          domain_name: "#{name}.s3-website-us-west-2.amazonaws.com",
          custom_origin_config: { http_port: 80, https_port: 443, origin_protocol_policy: 'http-only' },
        }],
      },
      default_cache_behavior: {
        target_origin_id: 'website',
        viewer_protocol_policy: 'redirect-to-https',
        forwarded_values: { query_string: false, cookies: { forward: 'none' } },
        min_ttl: 0,
      },
      default_root_object: phase == 'create' ? 'index.html' : 'home.html',
      custom_error_responses: {
        quantity: 1,
        items: [{ error_code: 404, response_page_path: '/404.html', response_code: '404' }],
      },
    }
    distribution_config config
  end
end
