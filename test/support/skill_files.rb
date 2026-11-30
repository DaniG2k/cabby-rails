require "prism"

# The agent skill in skills/cabby-rails, read as an agent reads it: Markdown files with fenced
# blocks and inline code.
module SkillFiles
  ROOT = File.expand_path("../../skills/cabby-rails", __dir__)
  FENCE = /^([ \t]*)```(\S*)[^\n]*\n(.*?)^\1```/m

  module_function

  # Path relative to the skill => text, for every Markdown file.
  def markdown
    @markdown ||= Dir[File.join(ROOT, "**/*.md")].to_h { |path| [path.delete_prefix("#{ROOT}/"), File.read(path)] }
  end

  def text = markdown.values.join("\n")

  # [language, body] of every fenced block.
  def blocks(language = nil)
    found = text.scan(FENCE).map { |_indent, lang, body| [lang, body] }
    language ? found.select { |lang, _| lang == language }.map(&:last) : found
  end

  # The inline code spans outside fenced blocks.
  def inline_code = text.gsub(FENCE, "").scan(/`([^`\n]+)`/).flatten

  # The lines of the given fenced blocks, without blank ones.
  def block_lines(language) = blocks(language).flat_map { |body| body.lines.map(&:strip) }.reject(&:empty?)

  # The front matter of SKILL.md.
  def front_matter
    YAML.safe_load(markdown.fetch("SKILL.md")[/\A---\n(.*?)\n---\n/m, 1].to_s)
  end

  # Regexps for the string literals of the Ruby files, interpolations matching any text but
  # the String constants of `namespace`, which stand for their value. Literals with fewer than
  # `fixed` characters of their own (such as "#{a}: #{b}") would match anything and are left out.
  def string_literals(paths, namespace: Cabby, fixed: 12)
    values = string_constants(namespace)
    sources = paths.flat_map { |path| literals(Prism.parse_file(path).value, values) }.uniq
    sources.select { |source| source.gsub(".*", "").delete("\\").length >= fixed }.map { |source| /\A#{source}\z/m }
  end

  # Name => value of the String constants in a module and the modules inside it; a name two
  # modules give different values is left out.
  def string_constants(mod, found = {}, seen = Set.new)
    return found unless seen.add?(mod)

    mod.constants(false).each do |name|
      value = mod.const_get(name, false)
      if value.is_a?(String)
        found[name] = found.key?(name) && found[name] != value ? nil : value
      elsif value.is_a?(Module) && value.name&.start_with?("#{mod.name}::")
        string_constants(value, found, seen)
      end
    end
    found
  end

  def literals(node, values)
    found = case node
            when Prism::StringNode then [Regexp.escape(node.unescaped)]
            when Prism::InterpolatedStringNode then [interpolated(node, values)]
            else []
            end
    found + node.compact_child_nodes.flat_map { |child| literals(child, values) }
  end

  def interpolated(node, values)
    node.parts.map do |part|
      case part
      when Prism::StringNode then Regexp.escape(part.unescaped)
      when Prism::InterpolatedStringNode then interpolated(part, values)
      else constant_value(part, values) || ".*"
      end
    end.join
  end

  # The escaped value of a String constant interpolated on its own (`#{PERIODIC_TIMERS}`).
  def constant_value(part, values)
    body = part.respond_to?(:statements) && part.statements&.body
    return unless body&.size == 1 && body.first.respond_to?(:full_name)

    value = values[body.first.full_name.split("::").last.to_sym]
    Regexp.escape(value) if value
  end
end
