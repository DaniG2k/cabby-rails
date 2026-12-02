require "test_helper"

# Signed stream names in the format the server verifies (an ActiveSupport::MessageVerifier
# message with SHA256 and JSON).
class SignedStreamsTest < ActiveSupport::TestCase
  test "the format is Rails' MessageVerifier with SHA256 and JSON" do
    with_cabby_config(secret: "s3cret") do
      rails = ActiveSupport::MessageVerifier.new("s3cret", digest: "SHA256", serializer: JSON).generate("room-1")

      assert_equal rails, Cabby.sign_stream("room-1")
      data = ["\"room-1\""].pack("m0")

      assert_equal "#{data}--#{OpenSSL::HMAC.hexdigest("SHA256", "s3cret", data)}", Cabby.sign_stream("room-1")
    end
  end

  test "streams_secret is the key, else the application secret" do
    with_cabby_config(secret: "app", streams_secret: "streams") do
      assert_equal "room", Cabby::SignedStreams.verify(Cabby.sign_stream("room"), "streams")
    end
    with_cabby_config(secret: "app") do
      assert_equal "room", Cabby::SignedStreams.verify(Cabby.sign_stream("room"), "app")
    end
  end

  test "verify_stream gives the name back, or nil" do
    with_cabby_config(secret: "s3cret") do
      signed = Cabby.sign_stream("chat:42")

      assert_equal "chat:42", Cabby.verify_stream(signed)
      assert_nil Cabby.verify_stream("#{signed[0..-2]}#{signed[-1] == "0" ? "1" : "0"}")
      assert_nil Cabby.verify_stream(signed.sub(/\A./, "X"))
      assert_nil Cabby.verify_stream("no-digest")
      assert_nil Cabby.verify_stream("a--b--c")
      assert_nil Cabby.verify_stream(nil)
      assert_nil Cabby.verify_stream(ActiveSupport::MessageVerifier.new("s3cret", digest: "SHA256",
                                                                                  serializer: JSON).generate([1]))
    end
  end

  test "without a key signing is a configuration error" do
    with_cabby_config do
      assert_raises(Cabby::ConfigurationError) { Cabby.sign_stream("room") }
      assert_raises(Cabby::ConfigurationError) { Cabby.verify_stream("x--y") }
    end
  end

  test "streams_secret: none turns signing off, whatever the application secret" do
    with_cabby_config(secret: "app", streams_secret: "none") do
      assert_raises(Cabby::ConfigurationError) { Cabby.sign_stream("room") }
    end
  end

  test "the view helper" do
    with_cabby_config(secret: "s3cret") do
      html = ActionController::Base.render(inline: "<%= cabby_signed_stream_name('room-9') %>")

      assert_equal Cabby.sign_stream("room-9"), CGI.unescapeHTML(html)
    end
  end
end
