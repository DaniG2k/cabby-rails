require "puma/plugin"
require "cabby/puma_server"

# Runs the Cabby server next to Puma in development, from config/puma.rb:
#
#   plugin :cabby if ENV["CABBY_IN_PUMA"]
#
# and, after the plugin line, optional settings:
#
#   cabby_command "bin/cabby --port=8080 ..."   # default: bin/cabby, run by the shell as in a Procfile
#   cabby_log "log/cabby.log"                   # default: Puma's output
#   cabby_pidfile "tmp/pids/cabby.pid"          # the default
#
# The server starts once Puma has booted and stops once Puma has stopped. It runs in a process
# group of its own, so Ctrl-C reaches Puma only, and it keeps running while Puma restarts
# (bin/rails restart, SIGUSR2). A server that a killed Puma left running is stopped on the next
# start. Puma loads this file; the gem never does.
module Puma
  class DSL
    def cabby_command(command) = @options[:cabby_command] = command.to_s

    def cabby_log(path) = @options[:cabby_log] = path.to_s

    def cabby_pidfile(path) = @options[:cabby_pidfile] = path.to_s
  end
end

Puma::Plugin.create do
  def start(launcher)
    options = launcher.options
    server = Cabby::PumaServer.new(command: options.fetch(:cabby_command, "bin/cabby"), log: options[:cabby_log],
                                   pidfile: options.fetch(:cabby_pidfile, "tmp/pids/cabby.pid"),
                                   log_writer: launcher.log_writer)
    events = launcher.events
    # Puma 7 renamed on_booted to after_booted.
    events.respond_to?(:after_booted) ? events.after_booted { server.start } : events.on_booted { server.start }
    # At exit rather than in the stopped hook, which Puma 6 and 7 run before they stop serving.
    # A restart replaces the process and runs no exit handlers; forked workers skip this one.
    puma = Process.pid
    at_exit { server.stop if Process.pid == puma }
  end
end
