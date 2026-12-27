# frozen_string_literal: true

module Gemkeep
  class GemfileParser
    Declaration = Struct.new(:name, :constraints, :options, :groups, :line, :kind, keyword_init: true)
    GemspecMetadata = Struct.new(:name, :version, :licenses, :required_ruby_version, keyword_init: true)
    Result = Struct.new(:sources, :ruby_version, :declarations, :gemspec, keyword_init: true)

    GEM_LINE_RE = /\A\s*gem\s+(['"])([^'"]+)\1(.*)$/
    SOURCE_RE = /\A\s*source\s+(['"])([^'"]+)\1/
    RUBY_RE = /\A\s*ruby\s+(['"])([^'"]+)\1/
    GROUP_RE = /\A\s*group\s+(.+?)\s+do\s*(?:#.*)?\z/
    BLOCK_OPEN_RE = /\bdo\s*(?:\|[^|]*\|)?\s*(?:#.*)?\z/
    BLOCK_END_RE = /\A\s*end\s*(?:#.*)?\z/
    GEMSPEC_DEP_RE = /\A\s*\w+\.add_(runtime_|development_)?dependency\s*\(?\s*(['"])([^'"]+)\2([^)]*)\)?/
    GEMSPEC_RUBY_RE = /\A\s*\w+\.required_ruby_version\s*=\s*(['"])([^'"]+)\1/
    GEMSPEC_NAME_RE = /\A\s*\w+\.name\s*=\s*(['"])([^'"]+)\1/
    GEMSPEC_VERSION_RE = /\A\s*\w+\.version\s*=\s*(['"])([^'"]+)\1/
    GEMSPEC_LICENSE_RE = /\A\s*\w+\.license\s*=\s*(['"])([^'"]+)\1/
    GEMSPEC_LICENSES_RE = /\A\s*\w+\.licenses\s*=\s*(?:\[([^\]]+)\]|%w\[([^\]]+)\])/
    STRING_LITERAL_RE = /['"]([^'"]+)['"]/
    OPTION_KV_RE = /
      \b(git|github|path|ref|tag|branch|require|group|groups|platforms)\s*:\s*
      (['"]([^'"]+)['"]|\[[^\]]*\]|:[A-Za-z0-9_]+|true|false)
    /x

    def self.parse_file(path)
      new.parse(File.read(path, encoding: 'UTF-8'))
    end

    def self.parse_gemspec_file(path)
      new.parse_gemspec(File.read(path, encoding: 'UTF-8'))
    end

    def parse(content)
      sources = []
      ruby_version = nil
      declarations = []
      block_stack = []

      content.to_s.gsub("\r\n", "\n").split("\n").each_with_index do |raw_line, idx|
        line = strip_comment(raw_line)
        next if line.strip.empty?

        if (match = GROUP_RE.match(line))
          block_stack.push(extract_group_names(match[1]))
          next
        elsif BLOCK_OPEN_RE.match?(line)
          block_stack.push([])
          next
        elsif BLOCK_END_RE.match?(line)
          block_stack.pop
          next
        end

        ruby_version = handle_gemfile_statement(line, idx + 1, block_stack, sources, declarations) || ruby_version
      end

      Result.new(sources: sources, ruby_version: ruby_version, declarations: declarations, gemspec: nil)
    end

    def parse_gemspec(content)
      meta = GemspecMetadata.new(name: nil, version: nil, licenses: [], required_ruby_version: nil)
      declarations = []

      content.to_s.gsub("\r\n", "\n").split("\n").each_with_index do |raw_line, idx|
        line = strip_comment(raw_line)
        next if line.strip.empty?

        parse_gemspec_metadata(line, meta)
        decl = parse_gemspec_dependency(line, idx + 1)
        declarations << decl if decl
      end

      Result.new(sources: [], ruby_version: meta.required_ruby_version, declarations: declarations, gemspec: meta)
    end

    private

    def handle_gemfile_statement(line, line_no, block_stack, sources, declarations)
      if (match = SOURCE_RE.match(line))
        sources << match[2]
        nil
      elsif (match = RUBY_RE.match(line))
        match[2]
      elsif (match = GEM_LINE_RE.match(line))
        declarations << build_declaration(match[2], match[3], block_stack.flatten.uniq, line_no, 'runtime')
        nil
      end
    end

    def build_declaration(name, rest, active_groups, line_no, default_kind)
      options = parse_options(rest)
      constraints = extract_constraints(rest)
      groups = merge_groups(active_groups, options)
      kind = groups.include?('development') || groups.include?('test') ? 'development' : default_kind
      Declaration.new(name: name, constraints: constraints, options: options, groups: groups,
                      line: line_no, kind: kind)
    end

    def extract_constraints(rest)
      without_options = rest.gsub(OPTION_KV_RE, '')
      without_options.scan(STRING_LITERAL_RE).flatten.map(&:strip).reject(&:empty?)
    end

    def parse_options(rest)
      options = {}
      rest.scan(OPTION_KV_RE) do |key, raw_value, quoted_value|
        options[key.to_sym] = normalize_option_value(raw_value, quoted_value)
      end
      options
    end

    def normalize_option_value(raw_value, quoted_value)
      return quoted_value if quoted_value
      return true if raw_value == 'true'
      return false if raw_value == 'false'
      return raw_value.delete_prefix(':') if raw_value.start_with?(':')

      raw_value.delete('[]').split(',').map { |item| item.strip.delete_prefix(':').delete("'\"") }.reject(&:empty?)
    end

    def extract_group_names(raw)
      raw.split(',').map { |part| part.strip.delete_prefix(':').delete("'\"") }.reject(&:empty?)
    end

    def merge_groups(active_groups, options)
      inline = Array(options[:group]) + Array(options[:groups])
      (active_groups + inline).map(&:to_s).uniq
    end

    def parse_gemspec_metadata(line, meta)
      meta.name = Regexp.last_match(2) if GEMSPEC_NAME_RE.match(line)
      meta.version = Regexp.last_match(2) if GEMSPEC_VERSION_RE.match(line)
      meta.required_ruby_version = Regexp.last_match(2) if GEMSPEC_RUBY_RE.match(line)
      meta.licenses << Regexp.last_match(2) if GEMSPEC_LICENSE_RE.match(line)

      return unless (match = GEMSPEC_LICENSES_RE.match(line))

      list = match[1] ? match[1].scan(STRING_LITERAL_RE).flatten : match[2].split
      meta.licenses.concat(list)
      meta.licenses.uniq!
    end

    def parse_gemspec_dependency(line, line_no)
      return unless (match = GEMSPEC_DEP_RE.match(line))

      kind = match[1] == 'development_' ? 'development' : 'runtime'
      constraints = match[4].scan(STRING_LITERAL_RE).flatten.map(&:strip).reject(&:empty?)
      groups = kind == 'development' ? ['development'] : ['default']
      Declaration.new(name: match[3], constraints: constraints, options: {}, groups: groups,
                      line: line_no, kind: kind)
    end

    def strip_comment(line)
      in_single = false
      in_double = false
      line.chars.each_with_index do |char, idx|
        in_single = !in_single if char == "'" && !in_double
        in_double = !in_double if char == '"' && !in_single
        return line[0...idx] if char == '#' && !in_single && !in_double
      end
      line
    end
  end
end
