# frozen_string_literal: true

require 'ohai'

# Chef runs on the test host. Read EC2 metadata from the isolated fixture
# instead of contacting the host's instance metadata service.
Ohai.config[:disabled_plugins] += [:EC2]
Ohai.config[:plugin_path] += [File.expand_path('../compute_contract/ohai', File.dirname(ENV.fetch('AWS_INTEGRATION_HARNESS')))]
