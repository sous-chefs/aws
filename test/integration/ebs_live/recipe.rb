# frozen_string_literal: true

node.override['ec2']['instance_id'] = ENV.fetch('EBS_TEST_INSTANCE')

aws_ebs_volume ENV.fetch('EBS_TEST_NAME') do
  region ENV.fetch('EBS_TEST_REGION')
  availability_zone ENV.fetch('EBS_TEST_ZONE')
  size 1
  volume_type 'gp3'
  encrypted true
  kms_key_id ENV.fetch('EBS_TEST_KEY')
  device ENV.fetch('EBS_TEST_DEVICE')
  tags('sous-chefs:ebs-test' => ENV.fetch('EBS_TEST_NAME'))
  action [:create, :attach]
end
