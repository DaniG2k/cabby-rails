# RuboCop cops for channel code that does not work when each command is one RPC call on a new
# channel instance:
#
#   bundle exec rubocop -r cabby/rails/rubocop --only Cabby
#
# or `require: [cabby/rails/rubocop]` in .rubocop.yml. For development only: the gem does not
# load RuboCop.
require "rubocop"
require "cabby/rails/compatibility/messages"
require "cabby/rails/rubocop/channel_class"
require "cabby/rails/rubocop/periodic_timers"
require "cabby/rails/rubocop/stream_callbacks"
require "cabby/rails/rubocop/channel_calls"
require "cabby/rails/rubocop/instance_variables"
