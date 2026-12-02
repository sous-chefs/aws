# aws_s3_directory

Download the objects under an S3 prefix into a dedicated local directory on a
POSIX host. The directory structure below the prefix is preserved.

```ruby
aws_s3_directory '/etc/myapp/config' do
  bucket 'application-config'
  prefix 'production/myapp/'
  region 'eu-west-2'
  owner 'myapp'
  group 'myapp'
  action :download
end
```

The resource adds a trailing slash to a non-empty `prefix` and discards that
prefix when mapping object keys to local paths. Set `prefix ''` to download the
whole bucket. Zero-byte folder markers are skipped. The resource rejects unsafe
keys, file and directory collisions (including names that differ only in case
or Unicode normalisation), and symlinks at managed paths or above the download
root. Use a canonical absolute path on hosts with symlinked system directories. Keep the
destination tree under the control of this resource while it converges.

`file_mode` defaults to `0600` and `directory_mode` to `0700`. Set `owner` and
`group` where another account needs to read the files. Existing unrelated files
and files whose keys disappeared from S3 are kept.

Each converge lists all pages and downloads each object's content so Chef can
compare it with the local file and atomically update changed files. Each file
is updated independently. The AWS identity needs `s3:ListBucket` and
`s3:GetObject`, plus `kms:Decrypt` where the objects use SSE-KMS.
