# aws Cookbook CHANGELOG

This file is used to list changes made in each version of the aws cookbook.

## [10.5.0](https://github.com/sous-chefs/aws/compare/v10.4.0...v10.5.0) (2026-12-24)


### Features

* support remote and inline CloudFormation stack templates ([#682](https://github.com/sous-chefs/aws/issues/682)) ([de6976f](https://github.com/sous-chefs/aws/commit/de6976f57918b2ea8bda140447c505f6657d77a2))


### Bug Fixes

* preserve temporary credentials and validate AWS role settings ([#681](https://github.com/sous-chefs/aws/issues/681)) ([cc42d61](https://github.com/sous-chefs/aws/commit/cc42d6137cafe277d88c33428da389c55f88846d))
* reconcile EC2 tags independently across multiple resources ([#680](https://github.com/sous-chefs/aws/issues/680)) ([f970950](https://github.com/sous-chefs/aws/commit/f970950466423509d934693a2fbb0a19a4db52b0))

## [10.4.0](https://github.com/sous-chefs/aws/compare/v10.3.0...v10.4.0) (2026-12-07)


### Features

* **cloudfront:** manage static site distributions ([#675](https://github.com/sous-chefs/aws/issues/675)) ([7da02e9](https://github.com/sous-chefs/aws/commit/7da02e91287224e0c9dc24d20fb84a339847f7df)), closes [#70](https://github.com/sous-chefs/aws/issues/70)
* **s3:** manage bucket website configuration ([#674](https://github.com/sous-chefs/aws/issues/674)) ([45c93c2](https://github.com/sous-chefs/aws/commit/45c93c2a946be96747a0b001d7f82db53d4d420d)), closes [#70](https://github.com/sous-chefs/aws/issues/70)

## [10.3.0](https://github.com/sous-chefs/aws/compare/v10.2.0...v10.3.0) (2026-12-07)


### Features

* **cloudwatch:** manage log groups and metric filters ([#649](https://github.com/sous-chefs/aws/issues/649)) ([2aa3636](https://github.com/sous-chefs/aws/commit/2aa36363524739935d3c9e8b99c1aa400d1e0aaa))
* **ebs:** modify existing volumes in place ([#663](https://github.com/sous-chefs/aws/issues/663)) ([26361cf](https://github.com/sous-chefs/aws/commit/26361cf16579c326910f3befcdc6c244b4777e97))
* **elb:** manage Application and Network load balancers ([#656](https://github.com/sous-chefs/aws/issues/656)) ([83fd789](https://github.com/sous-chefs/aws/commit/83fd78938a27a23713f551e4a397fad1d870247f))
* **lambda:** deploy functions and publish layers and versions ([#670](https://github.com/sous-chefs/aws/issues/670)) ([430f46c](https://github.com/sous-chefs/aws/commit/430f46c00c9eaf0ca5090346fb7070d727b91a6e))
* **lambda:** expose synchronous invocation results to Chef ([#672](https://github.com/sous-chefs/aws/issues/672)) ([c0c8111](https://github.com/sous-chefs/aws/commit/c0c81118c643f54cff016ac02a463ba14dc9f019))
* **lambda:** manage aliases permissions and SQS mappings ([#671](https://github.com/sous-chefs/aws/issues/671)) ([87afff6](https://github.com/sous-chefs/aws/commit/87afff6d43b7e972a1c5ce9d30a46cc9f6fbfb5e))
* **secretsmanager:** create and update secret values ([#667](https://github.com/sous-chefs/aws/issues/667)) ([cdcb0c5](https://github.com/sous-chefs/aws/commit/cdcb0c52b76fb5d423387014dfdd504316d9fc3c))
* **secretsmanager:** schedule secret deletion with recovery ([#668](https://github.com/sous-chefs/aws/issues/668)) ([13bbea4](https://github.com/sous-chefs/aws/commit/13bbea48f3a2cba85b06c7ac36c6224f75fc66ea))
* **sqs:** configure queue encryption and dead-letter routing ([#653](https://github.com/sous-chefs/aws/issues/653)) ([4a623d4](https://github.com/sous-chefs/aws/commit/4a623d41caa1d30689c7bcc5c6f5291ed36006cd))
* **sqs:** manage queue policies and tags ([#652](https://github.com/sous-chefs/aws/issues/652)) ([f7588e0](https://github.com/sous-chefs/aws/commit/f7588e06fe0f2d9d432cca227361a94e2f869d8b))
* **sqs:** manage standard and FIFO queues ([#651](https://github.com/sous-chefs/aws/issues/651)) ([c6ef802](https://github.com/sous-chefs/aws/commit/c6ef80269510122173bbe79970041c36840c151f))


### Bug Fixes

* **cloudwatch:** reconcile metric alarms ([#648](https://github.com/sous-chefs/aws/issues/648)) ([48d6309](https://github.com/sous-chefs/aws/commit/48d63096e341bb02741d801d1823c07a52ea2b37))
* **ebs:** delete volumes by ID and handle missing volumes ([#660](https://github.com/sous-chefs/aws/issues/660)) ([397d3ab](https://github.com/sous-chefs/aws/commit/397d3abe35134051bd3dc5a73b00e63d1c8ce7be))
* **ebs:** diagnose delayed KMS volume creation failures ([d921390](https://github.com/sous-chefs/aws/commit/d921390dd473760832e81519d4f764492b595fc1))
* **ebs:** reconcile existing attachments and no-op detaches ([#661](https://github.com/sous-chefs/aws/issues/661)) ([c9658df](https://github.com/sous-chefs/aws/commit/c9658df8c37e3c256b0c4b3b59d453189f720dd9))
* **ebs:** tag volumes and snapshots at creation ([#662](https://github.com/sous-chefs/aws/issues/662)) ([77f09f1](https://github.com/sous-chefs/aws/commit/77f09f16a72942691b203b173813fec54d9fa8e1))
* **elb:** reconcile Classic load balancer registration safely ([#655](https://github.com/sous-chefs/aws/issues/655)) ([f2807da](https://github.com/sous-chefs/aws/commit/f2807daa900473515d22689859b9281cae9d0a75))
* **ssm:** reject writes to Secrets Manager references ([#666](https://github.com/sous-chefs/aws/issues/666)) ([c219b3f](https://github.com/sous-chefs/aws/commit/c219b3f59c9fe38d537fbfbecc522340d0aab024))

## [10.2.0](https://github.com/sous-chefs/aws/compare/v10.1.0...v10.2.0) (2026-12-03)


### Features

* **s3:** manage bucket policy and encryption ([07355fb](https://github.com/sous-chefs/aws/commit/07355fbea5c13f1c350c5f22dbb9aacb777344b6))
* **s3:** manage objects, prefixes and public access ([0a57e7a](https://github.com/sous-chefs/aws/commit/0a57e7a91091f75a3d8337a682c67863fef2dc2c))


### Bug Fixes

* **aws:** cover remaining resources with the emulator ([1d5b907](https://github.com/sous-chefs/aws/commit/1d5b9072278343cc749899c79f2779c4a55ff153))
* **s3:** converge bucket versioning and file downloads ([8b1a7f0](https://github.com/sous-chefs/aws/commit/8b1a7f06f1732ec21f2ff592cd1b634c46bd0ff2))

## [10.1.0](https://github.com/sous-chefs/aws/compare/v10.0.0...v10.1.0) (2026-11-26)


### Features

* manage EC2 network interfaces ([#639](https://github.com/sous-chefs/aws/issues/639)) ([42fd972](https://github.com/sous-chefs/aws/commit/42fd972fc1a921e2dfc63f5c97a25c0a6f80bf65))

## [10.0.0](https://github.com/sous-chefs/aws/compare/v9.3.2...v10.0.0) (2026-11-11)


### ⚠ BREAKING CHANGES

* complete custom resource migration ([#528](https://github.com/sous-chefs/aws/issues/528))

### Features

* add verified Linux package handling for AWS agents ([#629](https://github.com/sous-chefs/aws/issues/629)) ([3d239b7](https://github.com/sous-chefs/aws/commit/3d239b7910f3817d5eeae077d6c9fff9fa91dcd6))
* complete custom resource migration ([#528](https://github.com/sous-chefs/aws/issues/528)) ([0638904](https://github.com/sous-chefs/aws/commit/0638904dcb8286ea7e0122ab1c204c8f7f47e217))
* manage SSM agent logging configuration ([#633](https://github.com/sous-chefs/aws/issues/633)) ([15d15e2](https://github.com/sous-chefs/aws/commit/15d15e2633889297d3b5a4c9616d09ae3d4f61d6))
* manage the Systems Manager agent on Linux ([#631](https://github.com/sous-chefs/aws/issues/631)) ([4b6ee98](https://github.com/sous-chefs/aws/commit/4b6ee98d51a5df86d59d652543232c1bc4bf563c))
* manage the unified CloudWatch agent on Linux ([#630](https://github.com/sous-chefs/aws/issues/630)) ([b10a98a](https://github.com/sous-chefs/aws/commit/b10a98a8bfa9f975b2f19756159880cf8b5956cb))

## [9.3.2](https://github.com/sous-chefs/aws/compare/v9.3.1...v9.3.2) (2026-04-21)


### Bug Fixes

* **deps:** resolve dependency issues by updating aws-parti tions to ~&gt; 1.525.0 ([#535](https://github.com/sous-chefs/aws/issues/535)) ([0afee60](https://github.com/sous-chefs/aws/commit/0afee60b3ee78350bbe04dd15652eb2742c83826))

## [9.3.1](https://github.com/sous-chefs/aws/compare/v9.3.0...v9.3.1) (2026-04-14)


### Bug Fixes

* **deps:** update aws-sdk-core to ~&gt; 3.126.2 to support imdsv2 ([#517](https://github.com/sous-chefs/aws/issues/517)) ([858894a](https://github.com/sous-chefs/aws/commit/858894a767bff182529f2df3ffa817e124085e0a))

## [9.3.0](https://github.com/sous-chefs/aws/compare/v9.2.3...v9.3.0) (2025-10-15)


### Features

* **cloudwatch:** Add treat_missing_data property to cloudwatch alarms ([#515](https://github.com/sous-chefs/aws/issues/515)) ([304af1e](https://github.com/sous-chefs/aws/commit/304af1eca67cf71efe693472aa09e94fbc516c94))


### Bug Fixes

* **ci:** Update CHANGELOG list formatting ([#519](https://github.com/sous-chefs/aws/issues/519)) ([7e8c191](https://github.com/sous-chefs/aws/commit/7e8c19181ef0c3f9a8122f4234a799d4fa58695d))

## [9.2.3](https://github.com/sous-chefs/aws/compare/9.2.2...v9.2.3) (2025-10-14)


### Bug Fixes

* **ci:** Update workflows to use release pipeline ([#513](https://github.com/sous-chefs/aws/issues/513)) ([45a6485](https://github.com/sous-chefs/aws/commit/45a6485c6cb7cee7e7abba34fd51729f4577fab3))

## 9.2.1 - *2024-11-18*

Standardise files with files in sous-chefs/repo-management

Standardise files with files in sous-chefs/repo-management

## 9.2.0 - *2024-10-27*

* Enable the use of the FIPS endpoint for the `S3_file` resource and update the `create_aws_interface` method to support this functionality

## 9.1.7 - *2024-07-10*

Standardise files with files in sous-chefs/repo-management

Standardise files with files in sous-chefs/repo-management

## 9.1.0 - *2023-08-17*

Allow attributes group and owner of s3_file to be String or Integer

## 9.0.14 - *2023-04-07*

* Standardise files with files in sous-chefs/repo-management
* Update workflows

## 9.0.13 - *2023-04-01*

Standardise files with files in sous-chefs/repo-management

## 9.0.12 - *2023-04-01*

Standardise files with files in sous-chefs/repo-management

## 9.0.11 - *2023-04-01*

Standardise files with files in sous-chefs/repo-management

## 9.0.10 - *2023-03-02*

Standardise files with files in sous-chefs/repo-management

## 9.0.9 - *2023-03-01*

Update workflows

## 9.0.8 - *2023-02-18*

Standardise files with files in sous-chefs/repo-management

## 9.0.7 - *2023-02-16*

Standardise files with files in sous-chefs/repo-management

## 9.0.6 - *2023-02-15*

Standardise files with files in sous-chefs/repo-management

## 9.0.5 - *2023-02-14*

Standardise files with files in sous-chefs/repo-management

## 9.0.4 - *2023-02-02*

Update checkout to v3 in ci.yml

## 9.0.3 - *2022-12-08*

* Standardise files with files in sous-chefs/repo-management
* Remove delivery folder

## 9.0.2 - *2021-11-06*

* Fixed array length comparison in ec2 `fallback_region` function

## 9.0.1 - *2021-11-04*

* Fixed a logic bug when relying on ec2 `fallback_region` from a local zone. Local zones have weird AZ names.

## 9.0.0 - *2021-09-01*

* resolved cookstyle error: resources/route53_record.rb:1:1 refactor: `Chef/Deprecations/ResourceWithoutUnifiedTrue`
* resolved cookstyle error: resources/security_group.rb:1:1 refactor: `Chef/Deprecations/ResourceWithoutUnifiedTrue`
* resolved cookstyle error: resources/ssm_parameter_store.rb:1:1 refactor: `Chef/Deprecations/ResourceWithoutUnifiedTrue`
* resolved cookstyle error: test/fixtures/cookbooks/aws_test/recipes/ssm_parameter_store.rb:93:7 convention: `Layout/LeadingCommentSpace`
* Require Chef 15.3+ for unified mode
* Require unified_mode for Chef 17+ support

## 8.4.1 - *2021-08-26*

## 8.4.0 - *2021-01-24*

* Sous Chefs Adoption
* Standardise files with files in sous-chefs/repo-management
* Cookstyle fixes
* feat(volume-type): add gp3 and io2 volume types to allowed types
* fix(ebs): update the ec2 gem and correct array membership test
* Update aws-sdk-kms to latest

## 8.3.1 (2020-12-04)

* Resolve cookstyle warnings - [@cookstyle](https://github.com/chef/cookstyle)
* Update AWS S3 gem dependency - [@arothian](https://github.com/arothian)

## 8.3.0 (2020-08-06)

* Cookstyle 6.2.9 Fixes - [@xorimabot](https://github.com/xorimabot)
* Ensure we have resource_name in addition to provides in resources - [@tas50](https://github.com/tas50)
* Avoid resource overloading for aws_route53_record - [@chakri-pd](https://github.com/chakri-pd)
* Avoid assigning a value only to return it - [@tas50](https://github.com/tas50)

## 8.2.0 (2020-02-11)

* Add documentation for return_key - [@mbaitelman](https://github.com/mbaitelman)
* Ignore tags with prefix aws: instead of aws - [@tamimkh](https://github.com/tamimkh)
* Remove unnecessary Foodcritic comments - [@tas50](https://github.com/tas50)
* Require Chef 12.15+ - [@tas50](https://github.com/tas50)

## 8.1.1 (2019-11-10)

* bump aws-partitions for aws-sdk-core fix - [@scalp42](https://github.com/scalp42)

## 8.1.0 (2019-11-08)

* Add Security group functionality (#379) - [@smcavallo](https://github.com/smcavallo)
* Adding support for virtualHost on s3
* Remove the long_description and if respond_to? in metadata.rb - [@tas50](https://github.com/tas50)
* Remove the ChefSpec matchers - [@tas50](https://github.com/tas50)
* Remove use_inline_resources in the provider - [@tas50](https://github.com/tas50)
* Remove the why-run check in the dynamo provider - [@tas50](https://github.com/tas50)
* Use platform? helpers where we can - [@tas50](https://github.com/tas50)
* Attempt to fix gem install issues with aws gems - [@majormoses](https://github.com/majormoses)

## 8.0.4 (2019-05-16)

* Added a basic chefspec test - [@dualbus](https://github.com/dualbus)
* Add code owners file - [@tas50](https://github.com/tas50)
* Rename the kitchen config - [@tas50](https://github.com/tas50)
* Cookstyle fixes - [@tas50](https://github.com/tas50)
* Add security section to the readme - [@smcavallo](https://github.com/smcavallo)
* mark all secret_access_key/session_token parameters as sensitive - [@smcavallo](https://github.com/smcavallo)
* account for timezone in setting s3 presigned url expiration - [@majormoses](https://github.com/majormoses)
* bump aws-sdk-* gems for aws-sigv4 compatibility - [@scalp42](https://github.com/scalp42)

## 8.0.3 (2018-12-21)

* Use the right alias - [@majormoses](https://github.com/majormoses)
* remove refs to `return_keys` - [@majormoses](https://github.com/majormoses)

## 8.0.2 (2018-12-18)

* add `alias_method` for `reutrn_key` and `return_keys` - [@majormoses](https://github.com/majormoses)

## 8.0.1 (2018-12-14)

* Fix the gem metadata to prevent failurs to install the gems - [@majormoses](https://github.com/majormoses)

## 8.0.0 (2018-12-14)

* Switch to aws-sdk-v3 gems and only install the minimum required gems - [@bdwyertech](https://github.com/bdwyertech)
* s3_file: Fixed local ETag calculation to handle file originally uploaded as multi part. - [@joshs85](https://github.com/joshs85)
* s3_file: Created s3_url property to be able to retrieve the pre signed url. - [@joshs85](https://github.com/joshs85)
* s3_file: Made secret access key and token sensitive properties so they don't show up in logs. - [@joshs85](https://github.com/joshs85)
* ssm_parameter_store: Fix namespacing issues and clean up the ssm_parameter_store resource parameters. This is a `BREAKING CHANGE` as it removes the parameters path from the key returned to the run_state. If you had a path such as `/creds-path/`, a credential called `some_token`, and a `return_keys` of `some-app`: `node.run_state['some-app']` will contain `{"some_token"=>"token_value"}` where previously it returned `{"/creds-path/some_token"=>"token_value"}`. As such you will need to update all refrences that use this. - [@bdwyertech](https://github.com/bdwyertech)
* ssm_parameter_store: add proper handling of pagination for path-based queries - [@bdwyertech](https://github.com/bdwyertech)
* Lock aws gems to their latest minor version to prevent installing every updated gem Amazon releases - [@majormoses](https://github.com/majormoses)

## 7.5.0 (2018-07-18)

* Fixing getting Route53 record when geo location is set
* added autoscaling resource
* Adds `http_proxy` to the AWS client options so the Seahorse client traverses the proxy if the environment variable is defined
* Cleanup tests so they can be more easily run outside Chef

## 7.4.1 (2018-05-17)

* Rescue Aws::EC2::Errors::InvalidSnapshotInUse with a friendly message

## 7.4.0 (2018-05-17)

* Allow installation of either aws-sdk v2 or v3
* Add support for STS assumed roles
* Add default empty hashes to several properties
* Resolve a few more Chef 14 incompatibilities
* Fix a failure when deleting ebs volumes

## 7.3.1 (2018-03-21)

* Check for nil as well as empty tags in ebs_volume

## 7.3.0 (2018-03-20)

* add aws_instance_role
* Add option to tag the new volumes and snapshots
* Added basic functionality for parameter store
* add `requester_pays` option to `s3_file`
* fix etag request via head_object when requester_pays
* Remove name property that isn't necessary
* Added SSM Parameter Store get functionality
* Chef 14: Avoid passing nils to remote_file in aws_s3_file resource

## 7.2.2 (2017-11-14)

* Resolve FC108 warning
* Make sure ip is listed as required for elastic_ip in the readme

## 7.2.1 (2017-09-08)

* Add missing aws_instance_term_protection matcher. Rename kinetic to kinesis matcher.

## 7.2.0 (2017-09-06)

* Add instance_term_protection resource
* Added named_iam_capability option to the cloudformation_stack resource

## 7.1.2 (2017-06-19)

* Multiple fixes to issues with the elastic_ip resource that prevented converges

## 7.1.1 (2017-06-16)

* Use the correct region value to prevent converge failures introduced in 7.0 with the ebs_volume resource
* Better handle snapshots when the user passes a volume_id instead of a snapshot ID
* Reload Ohai data when a ebs volume in attached or detached so the node data is correct
* Properly error if the user does not pass device to ebs_volume when its needed

## 7.1.0 (2017-06-16)

* Refactor and fix the secondary_ip resource

   * Fix failures that occured when assigning IPs via the resource (aka make it actually work)
   * Move all helpers out of the EC2 libary and into the resource itself
   * Instead of using open-uri to query the metadata endpoint use EC2 data from Ohai
   * Make IP a required property since we need that to run
   * Refactor the wait loop that broke notification when the resources updated
   * Reload Ohai data in the resource so downstream recipes will know about the new IP

## 7.0.0 (2017-06-15)

* The route53_record resource from the route53 resource has been moved into this cookbook. The resource is now named aws_route53_record, but can be referenced by the old name: route53_record. The resource now accepts all authentication methods supported by this cookbook and a new zone_name property can be used in place of the zone_id property so you now only need to know the name of the zone the record is placed into.
* Added a new aws_route53_zone resource for adding zones to Route53
* Added new aws_s3_bucket resource. This is a very simple resource at the moment, but it lays the groundwork for a more complex resource for adding buckets with ACLs and other features
* Converted all resources except for dynamodb_table to be custom resources. Logging and converging of resources has been updated and code has been cleaned up
* Simplified the cookbook libraries by collapsing most of the libraries into the individual resources. For the most part these just added unnecessary complexity to the cookbook
* Reworked how aws region information is determined and how the connection to AWS is initialized to work with some the new resources and the existing route53 resources
* Moved the libraries from the Opscode::Aws namespace to the AwsCookbook namespace.
* Large scale readme cleanup. There were multiple resources missing and some resources documented in 2 places. The documentation for resources is now ordered alphabetically and contains all actions and properties.
* Updated elastic_ip resource to reload ohai after changes so ohai data reflects the current node state
* Remove storage of IP information on the node when using the elastic_ip resource. This is a bad practice in general as node data can be changed or deleted by users or chef itself. This is potentially a breaking change for users that relied on this behavior.
* Updated resource_tag to properly support why-run mode

## 6.1.1 (2017-06-05)

* Resolve frozen string warning on Chef 13 in the s3_file rsource
* Resolve useless assignment cookstyle warning in the EC2 library
* Make the ELB deletion messaging consistent with the create messaging

## 6.1.0 (2017-05-01)

* Converted aws_cloudwath and aws_elb to custom resources with code cleanup
* Add create/delete actions to the aws_elb resource. This resource is currently not able to update the state of the ELB and does not setup health checks. It's mostly used to allow us to test the existing attach/detach actions, but it will be expanded in the future to allow for full ELB management
* Cleanup of the EC2 helper and removal of a few unnecessary helpers

## 6.0.0 (2017-04-27)

* Resolve deprecation warning in the chefspecs
* Remove the EBS Raid resource, which did not work on modern EC2 instance types and only worked on select Linux systems. We highly recommend users utilize provisioned IOPS on EBS volumes as they offer far greater reliability. If that's not an option you may want to pin to the 5.X release of this cookbook.
* Remove the ec2_hints recipe as newer Chef releases auto detect EC2 and don't require hints to be applied
* Use Chef's gem install in the metadata to handle gem installation. This increases the minimum required Chef release to 12.9
* Convert instance_monitoring to a custom resource with improved logging and converge notification
* Consider pending to be enabled as well within instance_monitoring to avoid enabling again

## 5.0.1 (2017-04-18)

* Fix for Issue #283 (error on aws_resource_tag): Updated deprecated Chef::Resource call with valid Chef::ResourceResolver drop-in

## 5.0.0 (2017-04-11)

* Calculate the presigned url after the md5 check as it may timeout when the existing file is very large
* Update testing for Chef 13 and use local delivery
* Update apache2 license string
* Require the latest ohai cookbook which fixes Chef 13 compatibility. With this change this cookbook now requires Chef 12.6 or later

## 4.2.2 (2017-02-24)

* Let the API decide what the default volume type is for EBS volumes. This doesn't actually change anything at the moment, but keeps us up to date with the defaults of the aws-sdk

## 4.2.1 (2017-02-24)

* Tweaks to the readme for clarity
* Remove Ubuntu 12.04 and openSUSE 13.2 from Test Kitchen matrix as these are both on the way to EOL
* Remove the sensitive, retries, and retry_delay from the s3_file resource for Chef 13 compatibility since chef itself defines these

## 4.2.0 (2017-01-21)

* README: Add ec2:ModifyInstanceAttribute to sample IAM policy (fixes #241)
* Added a new resource for managing CloudWatch alarms

## 4.1.3 (2016-11-01)

* Dont declare region twice in S3_file

## 4.1.2 (2016-10-04)

* Add matcher definitions for ChefSpec

## 4.1.1 (2016-09-19)

* Fix false "volume no longer exists" errors.
* Use alias_method to cleanup backwards compatibility in s3_file

## 4.1.0 (2016-09-19)

* Pass through retry_delay to remote_file
* Require ohai 4.0+ cookbook and use new compile_time method for ohai_hint resource
* Remove Chef 11 compatibility code in the aws-sdk gem install

## 4.0.0 (2016-09-15)

* Testing updates
* Require Chef 12.1 or later
* Use node.normal instead of node.set to avoid deprecation notices
* Warn in the logs if the default recipe is included
* Remove the ohai reload on every run in the hint recipe
* Remove chef 11 compat in the metadata

## 3.4.1 (2016-08-09)

* Modified find_snapshot_id method to make it work as intended
* Testing framework updates

## v3.4.0 (2016-06-30)

* Added retries property to s3_file
* Switched docker based test kitchen testing to kitchen-dokken
* Added chef_version support metadata
* Added suse, opensuse, and opensuseleap as supported platforms
* Fixed Assume role credentials bug

## v3.3.3 (2016-05-10)

* Add support for new ebs volume types: sc1 st1

## v3.3.2 (2016-04-13)

* Resolved no method error when using the elb resource
* Fixed a bug in the md5 check in the s3_file resource

## v3.3.1 (2016-03-25)

* Only install the aws-sdk gem at compile_time if chef-client supports that

## v3.3.0 (2016-03-25)

* The AWS gem is now automatically installed as needed by the providers
* Added ChefSpec matchers for: cloudformation_stack, dynamodb_table, elastic_lb, iam_*, kinetic_stream, scondary_ip.

## v3.2.0 (2016-03-23)

* Add the :delete action to the ebs_volume provider

## v3.1.0 (2016-03-22)

* Added the sensitive attribute to the s3_file provider
* s3_file provider now compares md5sums of local files against those in S3 to determine if the file should be downloaded during the chef-client run
* s3_file provider now properly handles region by defaulting to us-east-1 unless a region is provided in the resource
* An inspec test suite has been added for the s3_file provider
* s3 connection objects are no longer stored in a per-region hash as this is longer necessary with the changes to how connection objects are stored
* The region method in the S3 module has been removed as it wasn't being used after region handling refactoring in the 3.0 release

## v3.0.0 (2016-03-20)

### Breaking changes

* Removed the ability to use databags for credentials with the ebs_raid provider. You must now pass the credentials in via the resource, [@tas50]
* [#218] Remove support for Chef < 11.6.0, [@tas50]
* Switched to Ohai to gather information on the AWS instance instead of direct AWS metadata calls. This also removes the node['region'] attribute, which is no longer necessary. If you would like to mock the region for some reason in local testing set `node['ec2']['placement_availability_zone']` to the AZ, as this is used to determine the region, [@tas50]
* aws-sdk gem is no longer loaded in default recipe

### Other Changes

* [#172] Several new features (AWS CloudFormation Support, IAM Support, Kinesis, DynamoDB, and local auth options) [@vancluever]
* Changes the AWS connect to not be shared accross resources. This allows each resource to run against a different region or use different credentials, [@tas50]
* [#63] Add xfs support for ebs_raid filesystem, [@bazbremner]
* Fixed nil default value deprecation warnings in the providers, [@tas50]
* Fixed errors in the ebs_raid provider, [@tas50]
* Fixed missing values in the converge messaging in the ebs_volume provider, [@tas50]
* Fixed a failure when detaching ebs volumes, [@dhui]
* Added use_inline_resources to all providers, [@tas50]

## v2.9.3 (2016-03-07)

* Resolved a default value warning in ebs_raid when running Chef 12.7.2+
* Updated development and testing Gem dependencies
* Resolved the latest rubocop warnings

## v2.9.2 (2016-01-26)

* Fix a missing space in the ohai dependency

## v2.9.1 (2016-01-26)

* Require ohai 2.1.0 or later due to a bug in previous releases that prevented ohai hints from being created
* Added inspec tests for the ohai hint file creation
* Added supported platforms to the metadata so the platform badges will display on the Supermarket

## v2.9.0 (2016-01-26)

* [#191] Add region attribute to s3_file provider, [@zl4bv]
* [#203] Create the ec2 hint using the ohai provider for Windows compatibility, [@tas50]
* [#205] Fix elb register/deregister, [@obazoud]

## v2.8.0 (2016-01-21)

* [#192] Fix secondary_ip failure, add windows support, and document in the readme, [@Scythril]
* [#185] Update the aws-sdk dependency to the 2.2.X release, [@tas50]
* [#189] Loosen the dependency on the aws-sdk to bring in current releases, [@philoserf]
* [#183] Load the aws-sdk gem directly in the providers, [@shortdudey123]
* [#165] Fix encryption support in ebs_raid provider, [@DrMerlin]
* [#190] Add support for AssumeRole granted credentials using the either provided key or an instance profile, [@knorby]
* [#160] Add an attribute to define the region if you're not running in AWS [@ubiquitousthey]
* [#162] Update the Berksfile syntax, [@miketheman]
* Added testing in Travis CI
* Added a Gemfile with testing dependencies
* Added cookbook version and Travis CI status badges to the readme
* Test on the latest Chef releases instead of 11.16.0
* Update contributing and testing documentation
* Add Rakefile for simplified testing
* Add maintainers.md/maintainers.toml files and a Rake task for managing the MD file
* Update provider resources to use the Chef 11+ default_action format

## v2.7.2 (2015-06-29)

* [#124] Retain compatibility with Chef 11, [@dhui]
* [#128] Use correct pageable response from `aws-sdk` v2 update, [@drywheat]
* [#133] Fix ELB registration to detect correctly, deregister fix, [@purgatorio]
* [#154] Update the contributing guide, [@miketheman]
* [#156] Fix `ebs_raid` behavior without a `snapshot_id`, [@mkantor]
* Updates for ignores, use correct supermarket url, [@tas50]

## v2.7.1 (2015-06-04)

* Adding support for aws_session_token

## v2.7.0 (2015-04-06)

* Support for encrypted EBS volumes
* secondary_ip resource and provider
* Improvement of resource_tag id regex
* Add ChefSpec matchers for aws cookbook resources

## v2.6.6 (2015-05-06)

* [#123] Cleans up README and adds more metadata

## v2.6.5 (2015-03-19)

* [#110] Fix `chef_gem` compile time usage, also in conjunction with `chef-sugar` and Chef 11

## v2.6.4 (2015-02-18)

* Reverting all `chef_gem` `compile_time` edits

## v2.6.3 (2015-02-18)

* Fixing `chef_gem` with `Chef::Resource::ChefGem.method_defined?(:compile_time)`

## v2.6.2 (2015-02-18)

* Fixing `chef_gem` for Chef below 12.1.0

## v2.6.1 (2015-02-17)

* Being explicit about usage of the `chef_gem`'s `compile_time` property.
* Eliminating future deprecation warnings in Chef 12.1.0.

## v2.6.0 (2015-02-10)

* Convert to use aws-sdk instead of right_aws

## v2.5.0 (2014-10-22)

* [#60] Updates to CHANGELOG
* [#85] Lots of testing harness goodness
* [#89] Add a recipe to setup ec2 hints in ohai
* [#74] README and CHANGELOG updates
* [#65] Add a resource for enabling CloudWatch Detailed Monitoring
* [#90] Add tests for aws_instance_monitoring

## v2.4.0 (2014-08-07)

* [#64] - force proxy off for metadata queries

## v2.3.0 (2014-07-02)

* Added support for provisioning General Purpose (SSD) volumes (gp2)

## v2.2.2 (2014-05-19)

* [COOK-4655] - Require ec2 gem

## v2.2.0 (2014-04-23)

* [COOK-4500] Support IAM roles for ELB

## v2.1.1 (2014-03-18)

* [COOK-4415] disk_existing_raid resource name inconsistency

## v2.1.0 (2014-02-25)

### Improvement

* [COOK-4008] - Add name property for aws_elastic_ip LWRP

## v2.0.0 (2014-02-19)

* [COOK-2755] Add allocate action to the elastic ip resource
* [COOK-2829] Expose AWS credentials for ebs_raid LWRP as parameters
* [COOK-2935]
* [COOK-4213] Use use_inline_resources
* [COOK-3467] Support IAM role
* [COOK-4344] Add support for mounting existing raids and reusing volume
* [COOK-3859] Add VPC support (allocation_id) to AWS elastic_ip LWRPJoseph Smith

## v1.0.0

### Improvement

* [COOK-2829] - Expose AWS credentials for ebs_raid LWRP as parameters
* Changing attribute defaults begs a major version bump

## v0.101.6

### Bug

* [COOK-3475] - Fix an issue where invoking action detach in the `ebs_volume` provider when the volume is already detached resulted in a failure

## v0.101.4

### Improvement

* [COOK-3345] - Add `aws_s3_file` LWRP
* [COOK-3264] - Allow specifying of file ownership for `ebs_raid` resource `mount_point`

### Bug

* [COOK-3308] - Ensure mdadm properly allocates the device number

## v0.101.2

### Bug

* [COOK-2951]: aws cookbook has foodcritic failures

### Improvement

* [COOK-1471]: aws cookbook should mention the route53 cookbook

## v0.101.0

### Bug

* [COOK-1355]: AWS::ElasticIP recipe uses an old RightAWS API to associate an elastic ip address to an EC2 instance
* [COOK-2659]: `volume_compatible_with_resource_definition` fails on valid `snapshot_id` configurations
* [COOK-2670]: AWS cookbook doesn't use `node[:aws][:databag_name]`, etc. in `create_raid_disks`
* [COOK-2693]: exclude AWS reserved tags from tag update
* [COOK-2914]: Foodcritic failures in Cookbooks

### Improvement

* [COOK-2587]: Resource attribute for using most recent snapshot instead of earliest
* [COOK-2605]: "WARN: Missing gem '`right_aws`'" always prints when including 'aws' in metadata

### New Feature

* [COOK-2503]: add EBS raid volumes and provisioned IOPS support for AWS

## v0.100.6

* [COOK-2148] - `aws_ebs_volume` attach action saves nil `volume_id` in node

## v0.100.4

* Support why-run mode in LWRPs
* [COOK-1836] - make `aws_elastic_lb` idempotent

## v0.100.2

* [COOK-1568] - switch to chef_gem resource
* [COOK-1426] - declare default actions for LWRPs

## v0.100.0

* [COOK-1221] - convert node attribute accessors to strings
* [COOK-1195] - manipulate AWS resource tags (instances, volumes, snapshots
* [COOK-627] - add aws_elb (elastic load balancer) LWRP

## v0.99.1

* [COOK-530] - aws cookbook doesn't save attributes with chef 0.10.RC.0
* [COOK-600] - In AWS Cookbook specifying just the device doesn't work
* [COOK-601] - in aws cookbook :prune action keeps 1 less snapshot than snapshots_to_keep
* [COOK-610] - Create Snapshot action in aws cookbook should allow description attribute
* [COOK-819] - fix documentation bug in aws readme
* [COOK-829] - AWS cookbook does not work with most recent right_aws gem but no version is locked in the recipe

[#110]: https://github.com/chef-cookbooks/aws/issues/110
[#123]: https://github.com/chef-cookbooks/aws/issues/123
[#124]: https://github.com/chef-cookbooks/aws/issues/124
[#128]: https://github.com/chef-cookbooks/aws/issues/128
[#133]: https://github.com/chef-cookbooks/aws/issues/133
[#154]: https://github.com/chef-cookbooks/aws/issues/154
[#156]: https://github.com/chef-cookbooks/aws/issues/156
[#160]: https://github.com/chef-cookbooks/aws/issues/160
[#162]: https://github.com/chef-cookbooks/aws/issues/162
[#165]: https://github.com/chef-cookbooks/aws/issues/165
[#172]: https://github.com/chef-cookbooks/aws/issues/172
[#183]: https://github.com/chef-cookbooks/aws/issues/183
[#185]: https://github.com/chef-cookbooks/aws/issues/185
[#189]: https://github.com/chef-cookbooks/aws/issues/189
[#190]: https://github.com/chef-cookbooks/aws/issues/190
[#191]: https://github.com/chef-cookbooks/aws/issues/191
[#192]: https://github.com/chef-cookbooks/aws/issues/192
[#203]: https://github.com/chef-cookbooks/aws/issues/203
[#205]: https://github.com/chef-cookbooks/aws/issues/205
[#218]: https://github.com/chef-cookbooks/aws/issues/218
[#60]: https://github.com/chef-cookbooks/aws/issues/60
[#63]: https://github.com/chef-cookbooks/aws/issues/63
[#64]: https://github.com/chef-cookbooks/aws/issues/64
[#65]: https://github.com/chef-cookbooks/aws/issues/65
[#74]: https://github.com/chef-cookbooks/aws/issues/74
[#85]: https://github.com/chef-cookbooks/aws/issues/85
[#89]: https://github.com/chef-cookbooks/aws/issues/89
[#90]: https://github.com/chef-cookbooks/aws/issues/90
[@bazbremner]: https://github.com/bazbremner
[@dhui]: https://github.com/dhui
[@drmerlin]: https://github.com/DrMerlin
[@knorby]: https://github.com/knorby
[@miketheman]: https://github.com/miketheman
[@mkantor]: https://github.com/mkantor
[@obazoud]: https://github.com/obazoud
[@philoserf]: https://github.com/philoserf
[@purgatorio]: https://github.com/purgatorio
[@scythril]: https://github.com/Scythril
[@shortdudey123]: https://github.com/shortdudey123
[@tas50]: https://github.com/tas50
[@ubiquitousthey]: https://github.com/ubiquitousthey
[@vancluever]: https://github.com/vancluever
[@zl4bv]: https://github.com/zl4bv
