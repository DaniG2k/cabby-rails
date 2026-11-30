require "erb"
require "rails/generators"
require "generators/cabby/helpers"

module Cabby
  module Generators
    # bin/rails g cabby:client: app/javascript/cabby.js, a module that creates the app's @cabby/web
    # client from the layout's meta tags and, with Turbo, runs turbo_stream_from's elements on it
    # (startTurboStreams); its import as the first import of app/javascript/application.js; and
    # the import map pins. When a file is not as expected it changes nothing and prints what to
    # do by hand. Running it again changes nothing.
    class ClientGenerator < ::Rails::Generators::Base
      include Helpers

      source_root File.expand_path("templates", __dir__)

      NAME = "cabby".freeze
      MODULE = "app/javascript/#{NAME}.js".freeze
      APPLICATION = "app/javascript/application.js".freeze
      TURBO = "@hotwired/turbo-rails".freeze
      # A static import, with its module specifier; the names imported may span lines.
      IMPORT = /^[ \t]*import\s*(?:[\w$*{}\s,]+?\s*from\s*)?["']([^"'\n]+)["']/
      # Where an app renders the meta tags the module reads.
      VIEWS = %w[app/views/layouts/**/* app/helpers/**/*].freeze
      URL_TAG = /action_cable(?:_with_jwt)?_meta_tag|action-cable-url/
      # A hint only: a tag rendered another way is not seen.
      URL_HINT = "No layout or helper renders action_cable_meta_tag: without it the client connects to /cable " \
                 "on the app's own host. Add <%= action_cable_meta_tag %> (or action_cable_with_jwt_meta_tag) " \
                 "to the layout's <head>.".freeze

      SINCE_STEP = "The server needs a broker (--broker=memory, for example) to recover missed messages, and " \
                   "for turbo_streams_since: true in config/cabby.yml, with which pages also get the Turbo " \
                   "broadcasts made after their render.".freeze

      class_option :turbo, type: :boolean,
                           desc: "Run turbo_stream_from's elements on the client (startTurboStreams). " \
                                 "Default: when turbo-rails is loaded"

      # Every file is checked before any is changed.
      def set_up_the_client
        return unless app_file(IMPORTMAP)
        return if (@problem = problem)

        pins.each { |name| pin name }
        create_file MODULE, client_module
        update_file APPLICATION, with_the_import
      end

      def next_steps
        say ""
        if !app_file(IMPORTMAP)
          say "No config/importmap.rb: with a JavaScript bundler, install the browser client with " \
              "`#{bundler_install}`, then:\n\n#{steps(import_map: false)}"
        elsif @problem
          say "#{@problem} Nothing was changed. To set the client up by hand:\n\n#{steps}", :yellow
        else
          say "Other modules share the client: import { cabby } from \"#{NAME}\"."
          say SINCE_STEP if turbo?
        end
        say URL_HINT, :yellow unless views.match?(URL_TAG)
      end

      private

      def turbo? = options[:turbo].nil? ? turbo_loaded? : options[:turbo]

      # The import map names: the client, its Turbo stream source, and the module.
      def pins = ["@cabby/web", *("@cabby/web/turbo" if turbo?), NAME]

      # Why the module or application.js cannot be written as they should be, or nil.
      def problem
        application = app_file(APPLICATION)
        return "There is no #{APPLICATION}." unless application
        return "#{MODULE} exists with other content." unless [nil, client_module].include?(app_file(MODULE))

        imports = imports(application)
        return if imports.first == NAME
        return "#{APPLICATION} imports \"#{NAME}\", but not first." if imports.include?(NAME)

        "#{APPLICATION} does not import #{TURBO}." if turbo? && !imports.include?(TURBO)
      end

      # application.js with the module imported before its first import, or at its end: imports are
      # evaluated in order, each with what it imports, so the module runs before all of them.
      def with_the_import
        application = app_file(APPLICATION)
        return application if imports(application).first == NAME

        line = import_line(NAME)
        first = application.index(IMPORT)
        first ? application.dup.insert(first, line) : application + on_its_own_line(application, line)
      end

      # The module specifiers of a file's static imports, in order.
      def imports(text) = text.scan(IMPORT).flatten

      def import_line(name) = %(import "#{name}"\n)

      def client_module
        @client_module ||= ERB.new(File.read(File.join(self.class.source_root, "cabby.js.tt")), trim_mode: "-")
                              .result(binding)
      end

      # The layouts and helpers, as one text.
      def views
        @views ||= VIEWS.flat_map { |pattern| Dir[File.join(destination_root, pattern)] }
                        .select { |f| File.file?(f) }.map { |f| File.read(f) }.join("\n")
      end

      # The token the views render: :meta (cabby_token_meta_tag), :url (action_cable_with_jwt_meta_tag),
      # or nil (action_cable_meta_tag).
      def token
        if views.include?("cabby_token_meta_tag") then :meta
        elsif views.include?("action_cable_with_jwt_meta_tag") then :url
        end
      end

      def client_options
        case token
        when :meta then ", { token, refreshToken: tokenFromPage() }"
        when :url then ", { refreshToken: tokenFromPage() }"
        end
      end

      # What the generator writes, as steps to take by hand; a bundler imports the module by its path.
      def steps(import_map: true)
        files = { MODULE => client_module,
                  "#{APPLICATION}, as its first import#{" (before #{TURBO})" if turbo?}" =>
                    import_line(import_map ? NAME : "./#{NAME}") }
        files = { IMPORTMAP => pins.map { |name| Helpers.pin(name) }.join }.merge(files) if import_map
        files.map.with_index(1) do |(where, text), i|
          "  #{i}. #{where}:\n\n#{text.gsub(/^(?=.)/, "       ")}"
        end.join("\n")
      end
    end
  end
end
