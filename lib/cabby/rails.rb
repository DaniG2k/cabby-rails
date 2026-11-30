require "rails"
require "action_cable"
require "global_id/railtie"
require "cabby"
require "cabby/rails/serializer"
require "cabby/rails/identifiers"
require "cabby/rails/state"
require "cabby/rails/rpc"
require "cabby/rails/channel"
require "cabby/rails/remote_connections"
require "cabby/rails/helper"
require "cabby/rails/wiring"
require "cabby/rails/railtie"
require "cabby/rails/engine"

module Cabby
  module Rails
    SID_KEY = :cabby_rails_sid

    # The session id of the RPC call being handled (nil outside one), so app code can broadcast
    # to everyone but the client that sent a message.
    def self.current_sid = ActiveSupport::IsolatedExecutionState[SID_KEY]

    def self.with_sid(sid)
      previous = ActiveSupport::IsolatedExecutionState[SID_KEY]
      ActiveSupport::IsolatedExecutionState[SID_KEY] = sid
      yield
    ensure
      ActiveSupport::IsolatedExecutionState[SID_KEY] = previous
    end
  end
end
