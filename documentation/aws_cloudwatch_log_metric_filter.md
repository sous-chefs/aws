# aws_cloudwatch_log_metric_filter

Creates, updates, or deletes a filter identified by `log_group_name` and
`filter_name`. A filter emits `metric_value` (default `'1'`) into
`metric_namespace` and `metric_name` for events matching `filter_pattern`.

```ruby
aws_cloudwatch_log_group '/applications/orders' do
  retention 30
end

aws_cloudwatch_log_metric_filter 'order-errors' do
  log_group_name '/applications/orders'
  filter_pattern 'ERROR'
  metric_namespace 'Applications/Orders'
  metric_name 'Errors'
end

aws_cloudwatch 'orders-error-count' do
  namespace 'Applications/Orders'
  metric_name 'Errors'
  statistic 'Sum'
  period 60
  evaluation_periods 3
  datapoints_to_alarm 2
  threshold 10
  comparison_operator 'GreaterThanOrEqualToThreshold'
  treat_missing_data 'notBreaching'
end
```
