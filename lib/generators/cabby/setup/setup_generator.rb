require "rails/generators"
require "yaml"

module Cabby
  module Generators
    # bin/rails g cabby:setup: config/cabby.yml, adapter: cabby, the /_cabby endpoint, the
    # browser client's import map pin, and the cabby command that matches. Running it again
    # changes nothing.
    class SetupGenerator < ::Rails::Generators::Base
      source_root File.expand_path("templates", __dir__)

      ENVIRONMENTS = %w[development production].freeze
      MOUNT = %(  mount Cabby::Rails::RPC => "/_cabby"\n).freeze
      PIN = %(pin "@cabby/web", to: "cabby-web.min.js"\n).freeze
      OWN_PIN = %r{^\s*pin\s+["']@cabby/web["']}
      BUNDLER_INSTALL = "npm install github:DaniG2k/cabby-web#v0.1.0".freeze

      def create_config
        copy_file "cabby.yml", "config/cabby.yml", skip: true
      end

      def use_the_cabby_adapter
        path = File.join(destination_root, "config/cable.yml")
        return copy_file("cable.yml", "config/cable.yml") unless File.exist?(path)

        original = File.read(path)
        edited = CableYaml.new(original).with_adapter(ENVIRONMENTS)
        if edited.nil?
          @cable_instructions = true
        elsif edited == original
          say_status :identical, "config/cable.yml"
        else
          File.write(path, edited) unless options[:pretend]
          say_status :update, "config/cable.yml"
        end
      end

      def mount_the_endpoint
        path = File.join(destination_root, "config/routes.rb")
        return @routes_instructions = true unless File.exist?(path) && File.read(path).match?(/\.routes\.draw do/)
        return say_status(:identical, "config/routes.rb") if File.read(path).include?("Cabby::Rails::RPC")

        inject_into_file "config/routes.rb", MOUNT, after: /\.routes\.draw do[^\n]*\n/
      end

      # Only for apps with an import map; one that pins @cabby/web itself keeps its pin.
      def pin_the_browser_client
        path = File.join(destination_root, "config/importmap.rb")
        return @bundler_instructions = true unless File.exist?(path)
        return say_status(:identical, "config/importmap.rb") if File.read(path).match?(OWN_PIN)

        append_to_file "config/importmap.rb", PIN
      end

      def next_steps
        say ""
        if @cable_instructions
          say "config/cable.yml was left as it is: set `adapter: cabby` for development and production in " \
              "config/cable.yml.", :yellow
        end
        if @routes_instructions
          say "config/routes.rb was not changed: add `#{MOUNT.strip}` inside the routes block.", :yellow
        end
        if @bundler_instructions
          say "No config/importmap.rb: with a JavaScript bundler, install the browser client with " \
              "`#{BUNDLER_INSTALL}`."
        end
        say <<~TEXT
          Next:

            1. Give the app and the server the same secret, for example:
                 export CABBY_SECRET=$(bin/rails secret)
               (or put it in the credentials as cabby: { secret: ... }; config/cabby.yml reads either).

            2. Start the server next to the app:
                 #{cabby_command}

            3. Browsers connect to ws://localhost:8080/cable (url in config/cabby.yml).
        TEXT
      end

      private

      def cabby_command
        flags = ["--rpc_host=http://localhost:3000/_cabby", "--secret=$CABBY_SECRET"]
        # The server confirms Turbo Stream subscriptions itself with the key the gem gives Turbo.
        flags << "--turbo_streams" if defined?(::Turbo)
        "cabby #{flags.join(" ")}"
      end

      # Sets `adapter: cabby` in some sections of a cable.yml, line by line so comments, anchors
      # and other sections stay, and comments out the replaced adapter's settings in those
      # sections. nil when the file has a shape this does not handle.
      class CableYaml
        NOTE = "# The previous adapter's settings, not used by adapter: cabby:".freeze

        def initialize(text)
          @text = text
        end

        def with_adapter(environments)
          lines = environments.inject(@text.lines) { |current, env| current && set_adapter(current, env) }
          edited = lines&.join
          edited if edited && adapters_ok?(edited, environments)
        end

        private

        def set_adapter(lines, env)
          start = lines.index { |line| line.match?(/\A#{env}:\s*(#.*)?\Z/) }
          return append_section(lines, env) if start.nil? && lines.none? { |line| line.start_with?("#{env}:") }

          start && set_in_section(lines.dup, start)
        end

        def set_in_section(lines, start)
          block = section_lines(lines, start)
          indent = block.lazy.map { |i| lines[i][/\A( +)\S/, 1] }.find(&:itself) || "  "
          adapter = block.find { |i| lines[i].match?(/\A#{indent}adapter:/) }
          # A section that already uses the adapter is left as it is, other keys included.
          return lines if adapter && lines[adapter].match?(/adapter:\s*cabby\s*(#.*)?\Z/)

          unless adapter
            # After a merge key, so the section's own adapter wins over the merged one.
            merge = block.select { |i| lines[i].match?(/\A#{indent}<<:/) }.last
            adapter = (merge || start) + 1
            lines.insert(adapter, "#{indent}adapter: cabby\n")
            block = section_lines(lines, start)
          end
          lines[block] = with_previous_settings_commented(lines, block, adapter, indent)
          lines
        end

        # The section's lines with `adapter: cabby` and the settings of the adapter it replaces
        # (url, channel_prefix, connects_to and what is nested in them, ...) commented out under
        # a note: the cabby adapter reads none of them. Merge keys, comments and blank lines stay.
        def with_previous_settings_commented(lines, block, adapter, indent)
          noted = false
          block.flat_map do |i|
            next ["#{indent}adapter: cabby\n"] if i == adapter
            next [lines[i]] unless previous_setting?(lines[i], indent)

            note = noted ? [] : ["#{indent}#{NOTE}\n"]
            noted = true
            note + [lines[i].sub(/\A#{indent}/, "#{indent}# ")]
          end
        end

        def previous_setting?(line, indent)
          line.start_with?(indent) && !line.strip.empty? && !line.lstrip.start_with?("#") &&
            !line.match?(/\A#{indent}<<:/)
        end

        # The indented (or blank) lines after a section's key.
        def section_lines(lines, start)
          finish = start + 1
          finish += 1 while finish < lines.size && lines[finish].match?(/\A(\s|\z)/)
          ((start + 1)...finish)
        end

        def append_section(lines, env)
          separator = lines.last.to_s.end_with?("\n\n") || lines.empty? ? "" : "\n"
          lines + ["#{separator}#{env}:\n", "  adapter: cabby\n"]
        end

        # The result must parse with the adapter set and the other sections as they were.
        def adapters_ok?(edited, environments)
          before = parse(@text)
          after = parse(edited)
          return false unless before.is_a?(Hash) && after.is_a?(Hash)

          environments.all? { |env| after.dig(env, "adapter") == "cabby" } &&
            (before.keys - environments).all? { |key| before[key] == after[key] }
        rescue Psych::Exception
          false
        end

        def parse(text) = YAML.safe_load(text.gsub(/<%.*?%>/m, "erb"), aliases: true)
      end
    end
  end
end
