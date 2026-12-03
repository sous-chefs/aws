control 'default-suite' do
  impact 1.0
  title 'default suite converges locally'

  describe file('/tmp/aws-default-suite-ran') do
    it { should exist }
    its('content') { should match(/default suite converged/) }
  end
end

control 's3-directory' do
  impact 1.0
  title 'S3 prefix download materialises nested object content'

  describe file('/tmp/aws-s3-directory-fixture/nested/app.conf') do
    it { should be_file }
    its('content') { should eq 'application=on' }
    its('mode') { should cmp '0600' }
  end
end
