# Keeps what would be sent to the server.
class RecordingBroadcaster
  attr_reader :sent

  def initialize
    @sent = []
  end

  def broadcast(json)
    @sent << json
  end

  def shutdown = nil

  def payloads = sent.map { |json| JSON.parse(json) }
end
