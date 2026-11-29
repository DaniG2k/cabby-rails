require "test_helper"

# The @cabby/web client the gem carries, as an app with import maps gets it.
class BrowserClientTest < ActionDispatch::IntegrationTest
  FILE = File.expand_path("../../app/assets/javascripts/cabby-web.min.js", __dir__)
  BANNER = %r{\A/\*! @cabby/web (\d+\.\d+\.\d+) \| MIT License \| https://github\.com/DaniG2k/cabby-web \| commit ([0-9a-f]{40}) \*/\n}

  test "the gem carries the client, with the cabby-web version and commit it was built from" do
    assert File.file?(FILE), "#{FILE} is missing: rake client:vendor[<cabby-web checkout>,<version>]"
    refute_predicate File.size(FILE), :zero?, "#{FILE} is empty"
    assert_match BANNER, File.read(FILE)
  end

  test "the client is on the app's asset path" do
    asset = Rails.application.assets.load_path.find("cabby-web.min.js")

    assert asset, "cabby-web.min.js is not on the asset path"
    assert_equal FILE, asset.path.to_s
  end

  test "the pin cabby:setup writes resolves to the client, served as JavaScript" do
    imports = JSON.parse(Rails.application.importmap.to_json(resolver: ActionController::Base.helpers))["imports"]
    path = imports.fetch("@cabby/web")

    assert_match %r{\A/assets/cabby-web\.min-\w+\.js\z}, path

    get path

    assert_equal 200, response.status
    assert_equal "text/javascript", response.media_type
    assert_match BANNER, response.body
  end
end
