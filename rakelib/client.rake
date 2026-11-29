require_relative "client_vendor"

namespace :client do
  desc "Copy the @cabby/web browser client from a cabby-web checkout: rake client:vendor[../cabby-web,0.1.0]"
  task :vendor, %i[checkout version] do |_task, args|
    abort "usage: rake client:vendor[<cabby-web checkout>,<version>]" unless args[:checkout] && args[:version]

    commit = ClientVendor.new(checkout: args[:checkout], version: args[:version]).call
    puts "#{ClientVendor::TARGET}: @cabby/web #{args[:version]} (#{commit})"
  rescue ClientVendor::Error => e
    abort e.message
  end
end
