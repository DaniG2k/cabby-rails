require "test_helper"

class ConfigTest < Minitest::Test
  # Computed independently: printf "rpc-cable" | openssl dgst -sha256 -hmac "s3cret"
  RPC_BEARER_FOR_S3CRET = "edc2c1644849b3652a76c9230c6ddd1b3af60d5ab9c1822af2c0b60653f773a8".freeze
  # printf "broadcast-cable" | openssl dgst -sha256 -hmac "s3cret"
  BROADCAST_KEY_FOR_S3CRET = "b12500da392cd5dc51962f1b1c0ebf8919e34f0025bf418332ae1b9d13c5bcc7".freeze

  def test_reads_the_secrets_from_the_environment
    config = Cabby::Config.new("CABBY_SECRET" => "s3cret", "CABBY_HTTP_RPC_SECRET" => "rpc")

    assert_equal "s3cret", config.secret
    assert_equal "rpc", config.http_rpc_secret
  end

  def test_nothing_is_set_by_default
    config = Cabby::Config.new({})

    assert_nil config.secret
    assert_nil config.http_rpc_secret
    assert_nil config.rpc_bearer
  end

  def test_blank_and_none_values_are_unset_as_on_the_server
    config = Cabby::Config.new("CABBY_SECRET" => "none", "CABBY_HTTP_RPC_SECRET" => " ")

    assert_nil config.secret
    assert_nil config.http_rpc_secret

    config.secret = ""

    assert_nil config.secret
  end

  def test_settings_assigned_in_code_win_over_the_environment
    config = Cabby::Config.new("CABBY_SECRET" => "from-env")
    config.secret = "from-code"

    assert_equal "from-code", config.secret
  end

  def test_the_rpc_bearer_is_derived_from_the_secret
    config = Cabby::Config.new("CABBY_SECRET" => "s3cret")

    assert_equal RPC_BEARER_FOR_S3CRET, config.rpc_bearer
  end

  def test_an_explicit_http_rpc_secret_is_the_bearer
    config = Cabby::Config.new("CABBY_SECRET" => "s3cret", "CABBY_HTTP_RPC_SECRET" => "explicit")

    assert_equal "explicit", config.rpc_bearer
  end

  def test_an_http_rpc_secret_of_none_turns_the_bearer_off
    config = Cabby::Config.new("CABBY_SECRET" => "s3cret", "CABBY_HTTP_RPC_SECRET" => "none")

    assert_nil config.rpc_bearer
  end

  def test_secret_derivations
    assert_equal RPC_BEARER_FOR_S3CRET, Cabby::Secrets.rpc_bearer("s3cret")
    assert_equal BROADCAST_KEY_FOR_S3CRET, Cabby::Secrets.broadcast_key("s3cret")
  end

  def test_the_jwt_settings_and_their_defaults
    config = Cabby::Config.new({})

    assert_nil config.jwt_key
    assert_equal "jid", config.jwt_param
    assert_equal 3600, config.jwt_ttl

    config = Cabby::Config.new("CABBY_JWT_PARAM" => "token", "CABBY_JWT_TTL" => "600")

    assert_equal "token", config.jwt_param
    assert_equal 600, config.jwt_ttl
  end

  def test_the_jwt_key_is_the_jwt_secret_else_the_secret_as_on_the_server
    assert_equal "s3cret", Cabby::Config.new("CABBY_SECRET" => "s3cret").jwt_key
    assert_equal "jwt", Cabby::Config.new("CABBY_SECRET" => "s3cret", "CABBY_JWT_SECRET" => "jwt").jwt_key
    assert_equal "jwt", Cabby::Config.new("CABBY_JWT_SECRET" => "jwt").jwt_key
  end

  def test_a_jwt_secret_of_none_turns_tokens_off
    assert_nil Cabby::Config.new("CABBY_SECRET" => "s3cret", "CABBY_JWT_SECRET" => "none").jwt_key
  end

  def test_the_rpc_body_limit_defaults_to_16_mib
    assert_equal 16 * 1024 * 1024, Cabby::Config.new({}).rpc_max_body_size
  end

  def test_configure_yields_the_global_config
    previous = Cabby.config
    Cabby.config = Cabby::Config.new({})

    Cabby.configure { |c| c.secret = "block" }

    assert_equal "block", Cabby.config.secret
    assert_same Cabby.config, Cabby.config
  ensure
    Cabby.config = previous
  end
end
