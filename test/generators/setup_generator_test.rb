require "test_helper"
require "tmpdir"
require "rails/generators/test_case"
require "generators/cabby/setup/setup_generator"

class SetupGeneratorTest < Rails::Generators::TestCase
  tests Cabby::Generators::SetupGenerator
  destination Dir.mktmpdir("cabby-generator")
  Minitest.after_run { FileUtils.rm_rf(destination_root) }

  ROUTES = <<~RUBY.freeze
    Rails.application.routes.draw do
      # Define your application routes per the DSL in https://guides.rubyonrails.org/routing.html
      get "up" => "rails/health#show", as: :rails_health_check
    end
  RUBY

  # What `rails new` writes in Rails 8.1.
  CABLE = <<~YAML.freeze
    # Async adapter only works within the same process, so for manually triggering cable updates from a console,
    # and seeing results in the browser, you must do so from the web console running inside the dev process,
    # not a terminal started via bin/rails console! Add "console" to any action or any ERB template view
    # to make the web console appear.
    development:
      adapter: async

    test:
      adapter: test

    production:
      adapter: solid_cable
      connects_to:
        database:
          writing: cable
      polling_interval: 0.1.seconds
      message_retention: 1.day
  YAML

  setup do
    prepare_destination
    FileUtils.mkdir_p(File.join(destination_root, "config"))
  end

  test "a fresh app" do
    write("config/routes.rb", ROUTES)
    write("config/cable.yml", CABLE)

    output = run_generator

    assert_file "config/cabby.yml"
    assert_file "config/routes.rb", %r{routes\.draw do\n  mount Cabby::Rails::RPC => "/_cabby"\n}
    assert_file "config/cable.yml" do |cable|
      assert_equal "cabby", adapters(cable)["development"]
      assert_equal "cabby", adapters(cable)["production"]
      assert_equal "test", adapters(cable)["test"]
      assert_includes cable, "# Async adapter only works within the same process"
      assert_includes cable, "polling_interval: 0.1.seconds"
    end
    assert_match(%r{update\s+config/cable.yml}, output)
    assert_includes output, "cabby --rpc_host=http://localhost:3000/_cabby --secret=$CABBY_SECRET"
    assert_includes output, "CABBY_SECRET"
  end

  test "the generated config/cabby.yml holds no secret and loads in every environment" do
    write("config/routes.rb", ROUTES)
    write("config/cable.yml", CABLE)
    run_generator

    assert_file "config/cabby.yml" do |yaml|
      refute_match(/secret:\s*["']?\w{16,}/, yaml)
      assert_match(/ENV/, yaml)
    end
    %w[development test production].each do |env|
      config = Cabby::Config.new({}).load_file(File.join(destination_root, "config/cabby.yml"), env)

      assert_equal "http", config.broadcast_adapter, env
    end
  end

  test "running it twice changes nothing the second time" do
    write("config/routes.rb", ROUTES)
    write("config/cable.yml", CABLE)
    run_generator
    before = snapshot

    run_generator

    assert_equal before, snapshot
    assert_equal 1, File.read(File.join(destination_root, "config/routes.rb")).scan("Cabby::Rails::RPC").size
  end

  test "a cable.yml with comments and an anchor" do
    write("config/routes.rb", ROUTES)
    write("config/cable.yml", <<~YAML)
      # Shared settings
      default: &default
        adapter: redis
        url: <%= ENV.fetch("REDIS_URL") { "redis://localhost:6379/1" } %>

      development:
        <<: *default # from above
        channel_prefix: app_development

      test:
        adapter: test

      production:
        <<: *default
        channel_prefix: app_production
    YAML

    run_generator

    assert_file "config/cable.yml" do |cable|
      assert_equal({ "development" => "cabby", "test" => "test", "production" => "cabby" },
                   adapters(cable).slice("development", "test", "production"))
      assert_equal "redis", adapters(cable)["default"], "the shared block is left alone"
      assert_includes cable, "# Shared settings"
      assert_includes cable, "<<: *default # from above"
      assert_includes cable, "channel_prefix: app_production"
    end
  end

  test "the previous adapter's settings are commented out, with a note" do
    write("config/routes.rb", ROUTES)
    write("config/cable.yml", <<~YAML)
      development:
        adapter: async

      test:
        adapter: test

      production:
        adapter: redis
        url: <%= ENV.fetch("REDIS_URL") { "redis://localhost:6379/1" } %>
        channel_prefix: app_production
    YAML

    run_generator

    assert_file "config/cable.yml" do |cable|
      assert_equal <<~YAML, cable
        development:
          adapter: cabby

        test:
          adapter: test

        production:
          adapter: cabby
          # The previous adapter's settings, not used by adapter: cabby:
          # url: <%= ENV.fetch("REDIS_URL") { "redis://localhost:6379/1" } %>
          # channel_prefix: app_production
      YAML
      assert_equal({ "adapter" => "cabby" }, YAML.safe_load(cable)["production"])
    end

    before = snapshot
    run_generator
    assert_equal before, snapshot, "running it again changes nothing"
  end

  test "nested settings of the previous adapter are commented out whole" do
    write("config/routes.rb", ROUTES)
    write("config/cable.yml", CABLE)

    run_generator

    assert_file "config/cable.yml" do |cable|
      assert_equal({ "adapter" => "cabby" }, YAML.safe_load(cable)["production"])
      assert_includes cable, <<~YAML.gsub(/^/, "  ")
        adapter: cabby
        # The previous adapter's settings, not used by adapter: cabby:
        # connects_to:
        #   database:
        #     writing: cable
        # polling_interval: 0.1.seconds
        # message_retention: 1.day
      YAML
      assert_equal({ "adapter" => "cabby" }, YAML.safe_load(cable)["development"])
    end
  end

  test "a section that already uses adapter: cabby keeps its other keys" do
    write("config/routes.rb", ROUTES)
    original = "development:\n  adapter: cabby\n  custom: kept\n\n" \
               "test:\n  adapter: test\n\nproduction:\n  adapter: cabby\n"
    write("config/cable.yml", original)

    run_generator

    assert_file "config/cable.yml", original
  end

  test "an app without cable.yml gets one" do
    write("config/routes.rb", ROUTES)

    run_generator

    assert_file "config/cable.yml" do |cable|
      assert_equal({ "development" => "cabby", "test" => "test", "production" => "cabby" }, adapters(cable))
    end
  end

  test "an unexpected cable.yml is left alone, with what to change" do
    write("config/routes.rb", ROUTES)
    write("config/cable.yml", "development: { adapter: async }\ntest:\n  adapter: test\n")

    output = run_generator

    assert_file "config/cable.yml", "development: { adapter: async }\ntest:\n  adapter: test\n"
    assert_match(%r{set `adapter: cabby` for development and production in config/cable.yml}, output)
  end

  test "an app with an import map gets the browser client pinned, once" do
    write("config/importmap.rb", %(pin "application"\n))

    run_generator
    output = run_generator

    assert_file "config/importmap.rb", %(pin "application"\npin "@cabby/web", to: "cabby-web.min.js"\n)
    assert_match(%r{identical\s+config/importmap.rb}, output)
  end

  test "a pin of @cabby/web the app already has is kept" do
    own = %(pin "@cabby/web", to: "https://example.com/cabby-web.js"\n)
    write("config/importmap.rb", own)

    run_generator

    assert_file "config/importmap.rb", own
  end

  test "an app without an import map gets no pin and the line for bundlers" do
    output = run_generator

    assert_no_file "config/importmap.rb"
    assert_includes output, "npm install github:DaniG2k/cabby-web"
  end

  private

  def write(path, content) = File.write(File.join(destination_root, path), content)

  def snapshot
    Dir[File.join(destination_root, "**/*")].select { |f| File.file?(f) }.sort.to_h { |f| [f, File.read(f)] }
  end

  def adapters(yaml)
    data = YAML.safe_load(yaml.gsub(/<%=.*?%>/, "x"), aliases: true)
    data.transform_values { |section| section.is_a?(Hash) ? section["adapter"] : nil }
  end
end
