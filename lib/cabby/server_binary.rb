require "digest"
require "fileutils"
require "json"
require "net/http"
require "rbconfig"
require "stringio"
require "cabby/rails/version"

module Cabby
  # The prebuilt Cabby server in a directory (bin/dist for bin/cabby): installed from Cabby's
  # GitHub releases when missing or of another version than the pinned one, and verified
  # against the release's SHA256SUMS first. A pinned "0.5" takes the latest 0.5.x release and
  # is satisfied by any installed 0.5.x. The Ruby standard library alone: bin/cabby loads this
  # file, not Rails.
  class ServerBinary
    class Error < StandardError; end

    # GitHub's API for the releases repository; CABBY_RELEASES_URL points elsewhere (a mirror
    # that answers the same way, or tests).
    RELEASES_URL = "https://api.github.com/repos/DaniG2k/cabby-releases".freeze
    INSTALL_DOCS = "https://docs.cabbyhq.com/install".freeze
    VERSION_FORMAT = /\A\d+(\.\d+){0,2}\z/
    REDIRECTS = 5

    # Runs the server for bin/cabby: installs it if needed, then replaces this process with it,
    # so the server gets every argument and every signal.
    def self.exec(dir, version, args)
      path = new(dir, version).path
      Kernel.exec(path, *args)
    rescue Error, SystemCallError => e
      abort "bin/cabby: #{e.message}"
    end

    def initialize(dir, version, platform: RbConfig::CONFIG.values_at("host_cpu", "host_os"), log: $stderr,
                   releases_url: ENV.fetch("CABBY_RELEASES_URL", RELEASES_URL))
      @dir = dir
      @version = version.to_s
      @platform = platform
      @log = log
      @releases_url = releases_url.delete_suffix("/")
    end

    def executable = File.join(@dir, "cabby")

    # The executable, installed first unless it is there in the pinned version.
    def path
      install unless matches?(installed_version)
      executable
    end

    # The release name for this platform, or nil where Cabby has no prebuilt server.
    def target
      cpu, os = @platform
      if os.include?("darwin")
        "aarch64-apple-darwin" if cpu.match?(/\A(arm64|aarch64)\z/)
      elsif os.match?(/\Alinux(-gnu)?\z/)
        { "x86_64" => "x86_64-unknown-linux-gnu", "amd64" => "x86_64-unknown-linux-gnu",
          "aarch64" => "aarch64-unknown-linux-gnu", "arm64" => "aarch64-unknown-linux-gnu" }[cpu]
      end
    end

    # The version the installed executable reports, or nil.
    def installed_version
      return unless File.executable?(executable)

      IO.popen([executable, "--version"], err: File::NULL, &:read)[/\Acabby (\S+)/, 1]
    rescue SystemCallError
      nil
    end

    private

    def matches?(installed)
      !installed.nil? && (installed == @version || installed.start_with?("#{@version}."))
    end

    def install
      unless @version.match?(VERSION_FORMAT)
        raise Error, "#{@version.inspect} is not a Cabby version (such as 0.5.8, or 0.5 for the latest 0.5.x)"
      end
      raise Error, unsupported unless target

      release = find_release
      version = version_of(release)
      archive = "cabby-#{version}-#{target}.tar.gz"
      @log.puts "Installing Cabby #{version} (#{target}) in #{@dir}"
      data = download(release, archive)
      verify(archive, data, download(release, "SHA256SUMS"))
      put(unpack(data))
    end

    def unsupported
      "there is no prebuilt Cabby server for #{@platform.join("-")}: install the server another way " \
        "(#{INSTALL_DOCS}: the Docker image, or a build from source) and run `cabby` in place of bin/cabby."
    end

    # The release of a full version, or the latest stable one a partial version starts.
    def find_release
      return get_json("/releases/tags/v#{@version}") if @version.count(".") == 2

      stable = get_json("/releases?per_page=100").reject { |release| release["draft"] || release["prerelease"] }
      stable.select { |release| matches?(version_of(release)) }
            .max_by { |release| Gem::Version.new(version_of(release)) } or raise no_release
    end

    def version_of(release) = release.fetch("tag_name").delete_prefix("v")

    def no_release = Error.new("there is no Cabby release #{@version}")

    def get_json(path)
      response = fetch(URI("#{@releases_url}#{path}"), "application/vnd.github+json")
      raise no_release if response.is_a?(Net::HTTPNotFound)

      JSON.parse(body(response))
    rescue JSON::ParserError => e
      raise Error, "#{@releases_url}#{path} is not a list of releases: #{e.message}"
    end

    def download(release, name)
      asset = release.fetch("assets").find { |a| a["name"] == name } or
        raise Error, "release #{release["tag_name"]} has no #{name}"
      body(fetch(URI(asset.fetch("browser_download_url")), "application/octet-stream"))
    end

    # The response to a GET, after the redirects GitHub answers downloads with.
    def fetch(uri, accept, redirects = REDIRECTS)
      request = Net::HTTP::Get.new(uri, "Accept" => accept, "User-Agent" => "cabby-rails/#{Cabby::Rails::VERSION}")
      response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https", open_timeout: 10,
                                                     read_timeout: 60) { |http| http.request(request) }
      return response unless response.is_a?(Net::HTTPRedirection)
      raise Error, "too many redirects from #{uri}" if redirects.zero?

      fetch(uri + response["location"], accept, redirects - 1)
    rescue SystemCallError, IOError, Timeout::Error, SocketError, OpenSSL::SSL::SSLError => e
      raise Error, "could not download #{uri}: #{e.message}"
    end

    def body(response)
      return response.body if response.is_a?(Net::HTTPSuccess)

      raise Error, "could not download #{response.uri}: HTTP #{response.code}"
    end

    def verify(archive, data, sums)
      expected = sums.lines.map(&:split).find { |_, name| name&.delete_prefix("*") == archive }&.first
      raise Error, "SHA256SUMS does not list #{archive}" unless expected
      return if Digest::SHA256.hexdigest(data) == expected.downcase

      raise Error, "#{archive} does not match its checksum in SHA256SUMS: not installed"
    end

    # The `cabby` executable at the root of a release archive.
    def unpack(data)
      require "rubygems/package"
      require "zlib"
      Zlib::GzipReader.wrap(StringIO.new(data)) do |gzip|
        Gem::Package::TarReader.new(gzip).each do |entry|
          return entry.read if entry.file? && entry.full_name.delete_prefix("./") == "cabby"
        end
      end
      raise Error, "the release archive holds no cabby executable"
    end

    # Writes the executable next to its final place, then moves it there in one step, so a
    # running server or a concurrent start never sees half a file.
    def put(binary)
      FileUtils.mkdir_p(@dir)
      partial = "#{executable}.#{Process.pid}.tmp"
      File.binwrite(partial, binary)
      File.chmod(0o755, partial)
      File.rename(partial, executable)
    ensure
      FileUtils.rm_f(partial) if partial
    end
  end
end
