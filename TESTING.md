# Testing

## Local Validation

Run the standard local validation stack with:

```shell
cookstyle
chef exec rspec --format documentation
KITCHEN_LOCAL_YAML=kitchen.dokken.yml kitchen test default-ubuntu-2404 --destroy=always
```

CI runs the `default` suite once on Ubuntu 24.04 as an API smoke test. The full Dokken platform list remains available locally. Omit the instance name to run all configured platforms.

The `default` suite uses SDK stub responses and does not require live AWS credentials.

## AWS Emulator integration tests

The **AWS Emulator** CI jobs start the same pinned emulator with generated
credentials. Each suite uses the shared Chef runner and an InSpec profile to
verify service state over HTTPS with Workstation's bundled SDKs. Fixture recipes
and files live in the existing `test/fixtures/cookbooks/aws_test` cookbook.
Chef loads the repository cookbook directly with gem installation disabled.
Successful InSpec checks print the control name and result counts. Failed
checks print the full InSpec diagnostics.

- S3 verifies bucket settings, an encryption change from seeded SSE-KMS to
  SSE-S3, versioned uploads, presigned downloads, delete markers, and repeat
  convergence without another presigned GET. It also downloads an object prefix
  into a local directory and checks its content and permissions.
- DynamoDB verifies table creation, the partition key and capacity, then
  confirms that a second Chef converge makes no changes.
- Identity verifies IAM groups, users, roles and managed policies, and SSM
  Parameter Store.
- Orchestration verifies CloudFormation stacks, CloudWatch alarms, Kinesis
  streams, and Route 53 hosted zones and records.
- Compute exercises EC2, Auto Scaling and Classic Load Balancing resources.

The CloudWatch and SSM agent package, configuration and service lifecycles run
in the separate host-agent Kitchen suite below.

The launcher starts a fresh emulator for each suite and stops it on exit,
discarding any state left after a failed converge. Use it for the orchestration
and compute suites so a failed run cannot leave fixtures in a shared instance.

With AWS Emulator, Chef Workstation, `jq`, and `curl` installed on Linux, run:

```sh
bash test/integration/aws_emulator/run.sh s3
bash test/integration/aws_emulator/run.sh dynamodb
bash test/integration/aws_emulator/run.sh identity
bash test/integration/aws_emulator/run.sh orchestration
bash test/integration/aws_emulator/run.sh compute
```

For a running emulator in Docker, publish its HTTPS port only on loopback and
copy the generated CA and credentials file from the container. Set
`AWS_EMULATOR_ENDPOINT`, `AWS_EMULATOR_CA`, and `AWS_EMULATOR_CREDENTIALS` to the
loopback HTTPS URL and local file paths, then run
`chef exec ruby test/integration/s3_contract/run.rb emulator` or
`chef exec ruby test/integration/dynamodb_contract/run.rb emulator`.

To add a service, give it a fixture recipe and an InSpec profile with its
state assertions. Use the shared harness to converge the recipe and run the
profile, then register the suite in the launcher and CI matrix.

### Opt-in live S3 acceptance

The **S3 live acceptance** workflow is manual and runs only from `main`. Set up
a GitHub environment named `s3-live`, restricted to `main`, and configure these
environment variables:

- `AWS_S3_TEST_ROLE_ARN`: GitHub OIDC role in a dedicated AWS test account.
- `AWS_S3_TEST_ACCOUNT_ID`: that account's 12-digit ID.
- `AWS_S3_TEST_REGION`: region for the disposable bucket and test KMS key.
- `AWS_S3_TEST_KMS_KEY_ARN`: ARN of an existing customer-managed test key.

Limit the role's OIDC trust to the `repo:sous-chefs/aws:environment:s3-live`
subject and the `sts.amazonaws.com` audience. Give the role bucket and object
permissions only for `sous-chefs-s3-contract-*`, including policy, versioning,
encryption, public access block, and object version read/delete. Allow
`kms:GenerateDataKey` and `kms:Decrypt` on the designated test key.

The live run checks the caller's account before doing any work, creates a
unique bucket, and waits 15 minutes for first-time versioning propagation.
It additionally verifies inherited SSE-KMS and S3 Bucket Keys and tests a
bucket-policy denial. Cleanup removes object versions, delete markers and the
bucket. If a runner is forcibly interrupted, check the test account for a
leftover bucket with the `sous-chefs-s3-contract-` prefix.

## Live AWS Validation

Live suites are defined in `kitchen.live.yml` and grouped by capability:

- `storage`
- `identity`
- `network`
- `compute`
- `orchestration`

Run them manually when the required AWS environment variables and EC2 SSH key path are available.

## Host agents

Unit tests use local cookbooks and no AWS credentials:

```sh
chef exec rspec
cookstyle libraries/agent_packages.rb resources/*_agent.rb spec/resources/*_agent_spec.rb spec/unit/agent_packages_spec.rb
```

CI also runs `bundle exec rspec` and `bundle exec cookstyle` on Ruby 3.2. Install
the test dependencies with `bundle install`; the Gemfile selects a compatible Chef
runtime independently of the legacy runtime SDK constraints in `metadata.rb`.
The host-agent workflow additionally runs the full unit suite with Cinc
Workstation's bundled runtime.

The agent Kitchen suite installs real pinned AWS packages on Ubuntu 24.04 with
systemd, translates configuration and verifies service state. Downloads happen
before an internal Docker network isolates the runner. Dummy CloudWatch credentials
meet the local translator's profile requirement; they cannot access AWS.
The host requires Docker, Cinc Workstation, curl and shasum. Run from the cookbook:

```sh
export AWS_AGENT_PACKAGE_DIR="$(mktemp -d)"
sh test/prepare-agents.sh
export KITCHEN_YAML=kitchen.agents.yml
export KITCHEN_LOCAL_YAML=kitchen.agents.yml
chef install Policyfile.agents.rb
kitchen test default-ubuntu-2404 --destroy=always
docker network rm aws-agents-offline
```

Kitchen enforces two converges with zero updates on the second. The preparation
script selects ARM64 or x86-64 packages to match Docker and verifies fixed SHA-256
checksums. These agent tests do not require the SDK gems declared for API resources;
the suite disables automatic installation of that separate pinned dependency set.
The default `kitchen.yml` runs API stubs. Use `kitchen.agents.yml` explicitly for host agents; live AWS suites remain in `kitchen.live.yml`.

For removal testing, retain the default instance and switch to the removal run list:

```sh
kitchen converge default-ubuntu-2404
kitchen verify default-ubuntu-2404
AWS_AGENT_RUN_LIST=remove kitchen converge default-ubuntu-2404
AWS_AGENT_RUN_LIST=remove kitchen verify default-ubuntu-2404 --test-base-path=test/integration/remove
kitchen destroy default-ubuntu-2404
```

The removal converge also runs twice and requires zero updates on the second.
The verifier base-path override prevents Kitchen from also loading the default
installation assertions against the now-uninstalled agents.
SSM uses the vendor's custom-identity support with a synthetic instance ID and
dummy credentials in the isolated fixture. Live registration and AWS communication
are outside this suite.

### Opt-in live CloudWatch acceptance

With credentials for a test account, run the command below from the cookbook
directory. The runner checks the account ID and uses `us-west-2`. It creates
temporary log and alarm resources, publishes matching log events, waits for
the alarm to enter `ALARM`, and deletes the test resources on exit.

```bash
AWS_CLOUDWATCH_TEST_LIVE=1 AWS_CLOUDWATCH_TEST_ACCOUNT=123456789012 \
  chef exec ruby test/integration/cloudwatch_contract/live.rb
```

### Opt-in live EBS acceptance

Use a disposable running test instance and a KMS key ARN that the test role can
use for EBS. The runner checks the account and verifies the volume is encrypted
with that key and attached on the selected unused device. It detaches and
deletes the test volume on exit.

```bash
AWS_EBS_TEST_LIVE=1 AWS_EBS_TEST_ACCOUNT=123456789012 \
  AWS_EBS_TEST_REGION=us-west-2 AWS_EBS_TEST_INSTANCE=i-example \
  AWS_EBS_TEST_KMS_KEY_ARN=arn:aws:kms:us-west-2:123456789012:key/example \
  chef exec ruby test/integration/ebs_live/run.rb
```

### Opt-in live SQS legacy SDK acceptance

The SQS emulator suite exercises tagging with Workstation's current JSON
protocol SDK. The pinned emulator rejects legacy Query protocol tag updates.
To check the cookbook's pinned SDK against AWS, install the SQS and core gems
declared in the cookbook metadata into an isolated Ruby environment and run:

```bash
AWS_SQS_TEST_LIVE=1 AWS_SQS_TEST_ACCOUNT=123456789012 \
  ruby test/integration/sqs_contract/live_legacy_tags.rb
```

The script checks the caller's account, uses `us-west-2`, and deletes its
temporary queue after checking tag creation, removal, and updates.
