# frozen_string_literal: true

module Gemkeep
  class LockfileParser
    GemSpec = Struct.new(:name, :version, :platform, :source_type, :remote, :revision, :dependencies,
                         keyword_init: true)
    Dependency = Struct.new(:name, :constraints, :pinned, keyword_init: true)
    Result = Struct.new(:specs, :dependencies, :platforms, :ruby_version, :bundled_with, :remotes, keyword_init: true)

    SPEC_LINE_RE = /\A    ([A-Za-z0-9_.-]+) \(([^)\s]+)(?: ([^)]+))?\)\z/
    SUBDEP_LINE_RE = /\A      ([A-Za-z0-9_.-]+)(?: \((.+)\))?\z/
    DEP_LINE_RE = /\A  ([A-Za-z0-9_.-]+)(?: \((.+)\))?(!)?\z/
    SECTION_HEADERS = [
      'GEM',
      'GIT',
      'PATH',
      'PLATFORMS',
      'DEPENDENCIES',
      'BUNDLED WITH',
      'RUBY VERSION'
    ].freeze

    def self.parse_file(path)
      new.parse(File.read(path, encoding: 'UTF-8'))
    end

    def parse(content)
      lines = content.to_s.gsub("\r\n", "\n").split("\n")
      state = reset_state
      lines.each { |line| process_line(line, state) }
      flush_current_spec(state)
      Result.new(
        specs: state[:specs],
        dependencies: state[:dependencies],
        platforms: state[:platforms],
        ruby_version: state[:ruby_version],
        bundled_with: state[:bundled_with],
        remotes: state[:remotes]
      )
    end

    private

    def reset_state
      {
        section: nil,
        in_specs: false,
        current_remote: nil,
        current_revision: nil,
        current_spec: nil,
        specs: [],
        dependencies: [],
        platforms: [],
        remotes: [],
        ruby_version: nil,
        bundled_with: nil
      }
    end

    def process_line(line, state)
      return flush_section(state) if line.strip.empty?

      if section_header?(line)
        flush_current_spec(state)
        state[:section] = line.strip
        state[:in_specs] = false
        state[:current_remote] = nil
        state[:current_revision] = nil
        return
      end

      dispatch_section_line(line, state)
    end

    def section_header?(line)
      SECTION_HEADERS.include?(line.strip)
    end

    def dispatch_section_line(line, state)
      case state[:section]
      when 'GEM', 'GIT', 'PATH'
        parse_source_line(line, state)
      when 'PLATFORMS'
        state[:platforms] << line.strip
      when 'DEPENDENCIES'
        parse_dependency_line(line, state)
      when 'RUBY VERSION'
        state[:ruby_version] = line.strip
      when 'BUNDLED WITH'
        state[:bundled_with] = line.strip
      end
    end

    def parse_source_line(line, state)
      if line.start_with?('  remote: ')
        state[:current_remote] = line.sub('  remote: ', '').strip
        state[:remotes] << state[:current_remote] unless state[:remotes].include?(state[:current_remote])
      elsif line.start_with?('  revision: ')
        state[:current_revision] = line.sub('  revision: ', '').strip
      elsif line.strip == 'specs:'
        state[:in_specs] = true
      elsif state[:in_specs]
        parse_spec_or_subdep(line, state)
      end
    end

    def parse_spec_or_subdep(line, state)
      if (match = SPEC_LINE_RE.match(line))
        flush_current_spec(state)
        state[:current_spec] = GemSpec.new(
          name: match[1],
          version: match[2],
          platform: match[3],
          source_type: state[:section].downcase,
          remote: state[:current_remote],
          revision: state[:current_revision],
          dependencies: []
        )
      elsif (match = SUBDEP_LINE_RE.match(line)) && state[:current_spec]
        state[:current_spec].dependencies << match[1]
      end
    end

    def parse_dependency_line(line, state)
      return unless (match = DEP_LINE_RE.match(line))

      raw_constraints = match[2] ? match[2].split(',').map(&:strip) : []
      state[:dependencies] << Dependency.new(
        name: match[1],
        constraints: raw_constraints,
        pinned: !match[3].nil?
      )
    end

    def flush_section(state)
      flush_current_spec(state)
      state[:in_specs] = false
    end

    def flush_current_spec(state)
      return unless state[:current_spec]

      state[:specs] << state[:current_spec]
      state[:current_spec] = nil
    end
  end
end
