require "fileutils"
require "json"
require "open3"

# Copies the single-file build of @cabby/web (dist/cabby-web.min.js) from a cabby-web checkout
# into the gem, with the commit it was built from added to its banner. The checkout must be at
# the stated version, committed, and built (npm run build).
class ClientVendor
  class Error < StandardError; end

  TARGET = File.expand_path("../app/assets/javascripts/cabby-web.min.js", __dir__)

  def initialize(checkout:, version:, target: TARGET)
    @checkout = File.expand_path(checkout)
    @version = version.to_s
    @target = target
  end

  def call
    check_version
    raise Error, "#{@checkout} has uncommitted changes" unless git("status", "--porcelain").empty?

    commit = git("rev-parse", "HEAD").strip
    FileUtils.mkdir_p(File.dirname(@target))
    File.write(@target, built.sub(%r{ \*/\n}, " | commit #{commit} */\n"))
    commit
  end

  private

  def check_version
    package = JSON.parse(File.read(File.join(@checkout, "package.json")))
    return if package["version"] == @version

    raise Error, "#{@checkout} is @cabby/web #{package["version"]}, not #{@version}"
  end

  def built
    path = File.join(@checkout, "dist/cabby-web.min.js")
    raise Error, "#{path} is missing: run npm run build in #{@checkout}" unless File.file?(path)

    source = File.read(path)
    banner = "/*! @cabby/web #{@version} | MIT License | https://github.com/DaniG2k/cabby-web */\n"
    raise Error, "#{path} was not built for #{@version}: run npm run build" unless source.start_with?(banner)

    source
  end

  def git(*args)
    out, status = Open3.capture2e("git", "-C", @checkout, *args)
    raise Error, "git #{args.join(" ")} failed in #{@checkout}: #{out}" unless status.success?

    out
  end
end
