# frozen_string_literal: true

require 'spec_helper'
require 'aws-sdk-s3'

describe 'aws_s3_directory' do
  platform 'ubuntu', '24.04'
  step_into :aws_s3_directory

  let(:client) { Aws::S3::Client.new(region: 'eu-west-2', stub_responses: true) }
  let(:root) { File.realpath(Dir.mktmpdir('aws-s3-directory-spec-')) }
  let(:destination) { File.join(root, 'config') }
  let(:requests) { client.api_requests.map { |request| request.values_at(:operation_name, :params) } }

  before do
    stubbed_client = client
    allow(Aws::S3::Client).to receive(:new).and_return(stubbed_client)
  end

  after { FileUtils.remove_entry(root) }

  def converge_download
    target = destination
    chef_runner_instance.converge_block do
      aws_s3_directory target do
        bucket 'app-config'
        prefix 'production'
        region 'eu-west-2'
      end
    end
  end

  it 'downloads nested files across pages and declares atomic file updates' do
    pages = [
      { contents: [{ key: 'production/', size: 0 }, { key: 'production/app.conf', size: 3, etag: '"one"' }], next_continuation_token: 'next' },
      { contents: [{ key: 'production/nested/db.conf', size: 3, etag: '"two"' }] },
    ]
    client.stub_responses(:list_objects_v2, pages)
    client.stub_responses(:get_object, [{ body: 'app' }, { body: 'sql' }])

    run = converge_download

    expect(run).to create_directory(File.join(destination, 'nested'))
    expect(run).to create_remote_file(File.join(destination, 'app.conf')).with(mode: '0600', atomic_update: true)
    expect(run).to create_remote_file(File.join(destination, 'nested', 'db.conf'))
    expect(requests[1]).to eq([:list_objects_v2, { bucket: 'app-config', prefix: 'production/', continuation_token: 'next' }])
    expect(requests[2].last).to include(key: 'production/app.conf', if_match: '"one"')
  end

  it 'rejects unsafe keys on later pages before changing the destination' do
    client.stub_responses(:list_objects_v2, [
                            { contents: [{ key: 'production/app.conf' }], next_continuation_token: 'next' },
                            { contents: [{ key: 'production/../outside' }] },
                          ])

    expect { converge_download }.to raise_error(Chef::Exceptions::ValidationFailed, /Unsafe S3 object key/)
    expect(File).not_to exist(destination)
    expect(requests.map(&:first)).to eq(%i(list_objects_v2 list_objects_v2))
  end

  it 'rejects existing symlinks in managed paths' do
    Dir.mkdir(destination)
    File.symlink(root, File.join(destination, 'linked'))
    client.stub_responses(:list_objects_v2, contents: [{ key: 'production/linked/outside' }])

    expect { converge_download }.to raise_error(Chef::Exceptions::ValidationFailed, /Incompatible S3 download destination/)
    expect(requests.map(&:first)).to eq([:list_objects_v2])
  end

  it 'rejects a symlink above the download root before accessing S3' do
    redirected = File.join(root, 'redirected')
    Dir.mkdir(redirected)
    File.symlink(redirected, destination)
    allow(self).to receive(:destination).and_return(File.join(destination, 'config'))

    expect { converge_download }.to raise_error(Chef::Exceptions::ValidationFailed, /Incompatible S3 download destination/)
    expect(requests).to be_empty
    expect(Dir.children(redirected)).to be_empty
  end

  it 'rejects an object that collides with a parent directory' do
    client.stub_responses(:list_objects_v2, contents: [{ key: 'production/nested' }, { key: 'production/nested/file' }])

    expect { converge_download }.to raise_error(Chef::Exceptions::ValidationFailed, /Conflicting S3 objects/)
    expect(requests.map(&:first)).to eq([:list_objects_v2])
  end

  it 'rejects names that would overlap on a case-insensitive filesystem' do
    client.stub_responses(:list_objects_v2, contents: [{ key: 'production/APP' }, { key: 'production/app' }])

    expect { converge_download }.to raise_error(Chef::Exceptions::ValidationFailed, /Conflicting S3 objects/)
    expect(requests.map(&:first)).to eq([:list_objects_v2])
  end
end
