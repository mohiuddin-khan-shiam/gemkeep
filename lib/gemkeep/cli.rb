# frozen_string_literal: true

require 'json'
require 'optparse'

module Gemkeep
  class CLI
    EXIT_OK = 0
    EXIT_FINDINGS = 1
    EXIT_ERROR = 2

    def initialize(stdout: $stdout, stderr: $stderr)
      @stdout = stdout
      @stderr = stderr
    end

    def run(argv)
      args = argv.dup
      command = args.shift

      case command
      when nil, 'help', '-h', '--help'
        print_help
        EXIT_OK
      when 'version', '-v', '--version'
        @stdout.puts "gemkeep #{Gemkeep::VERSION}"
        EXIT_OK
      when 'init-policy'
        run_init_policy(args)
      when 'audit'
        run_audit(args)
      else
        @stderr.puts "Unknown command: #{command}"
        @stderr.puts "Run 'gemkeep help' for usage."
        EXIT_ERROR
      end
    rescue OptionParser::ParseError, JSON::ParserError, Errno::ENOENT, Gemkeep::Error => e
      @stderr.puts "gemkeep error: #{e.message}"
      EXIT_ERROR
    end

    private

    def run_audit(args)
      opts = parse_audit_options(args)
      base_dir = args.shift || '.'
      gemfile = load_gemfile(opts[:gemfile] || File.join(base_dir, 'Gemfile'), required: !opts[:gemfile].nil?)
      lockfile = load_lockfile(opts[:lockfile] || File.join(base_dir, 'Gemfile.lock'), required: !opts[:lockfile].nil?)
      gemspec = load_gemspec(opts[:gemspec], base_dir)
      policy = load_policy(opts[:policy], opts[:target_ruby])

      report = Auditor.new(policy: policy).audit(gemfile: gemfile, lockfile: lockfile, gemspec: gemspec)
      output = Reporter.new.render(report, format: opts[:format])
      emit_output(output, opts[:output])
      determine_exit_code(report, opts[:fail_on])
    end

    def run_init_policy(args)
      output_path = 'policy.json'
      OptionParser.new do |parser|
        parser.on('-o', '--output FILE', 'Destination policy JSON path') { |v| output_path = v }
      end.parse!(args)

      sample = Auditor::DEFAULT_POLICY.merge('allowed_licenses' => %w[MIT BSD-2-Clause BSD-3-Clause Apache-2.0 ISC])
      File.write(output_path, "#{JSON.pretty_generate(sample)}\n")
      @stdout.puts "Wrote sample policy to #{output_path}"
      EXIT_OK
    end

    def parse_audit_options(args)
      opts = { format: 'terminal', fail_on: 'error' }
      OptionParser.new do |parser|
        parser.on('--gemfile FILE', 'Path to Gemfile') { |v| opts[:gemfile] = v }
        parser.on('--lockfile FILE', 'Path to Gemfile.lock') { |v| opts[:lockfile] = v }
        parser.on('--gemspec FILE', 'Path to .gemspec') { |v| opts[:gemspec] = v }
        parser.on('--policy FILE', 'Path to JSON policy file') { |v| opts[:policy] = v }
        parser.on('-f', '--format FMT', 'Output format: terminal, json, markdown, spdx') { |v| opts[:format] = v }
        parser.on('-o', '--output FILE', 'Write report to FILE instead of stdout') { |v| opts[:output] = v }
        parser.on('--fail-on LEVEL', 'Exit 1 threshold: error, warn, none') { |v| opts[:fail_on] = v }
        parser.on('--target-ruby VER', 'Expected Ruby version (e.g. 3.3.0)') { |v| opts[:target_ruby] = v }
      end.parse!(args)
      opts
    end

    def load_gemfile(path, required:)
      if File.file?(path)
        GemfileParser.parse_file(path)
      elsif required
        raise Gemkeep::Error, "Gemfile not found: #{path}"
      end
    end

    def load_lockfile(path, required:)
      if File.file?(path)
        LockfileParser.parse_file(path)
      elsif required
        raise Gemkeep::Error, "Gemfile.lock not found: #{path}"
      end
    end

    def load_gemspec(explicit_path, base_dir)
      if explicit_path
        raise Gemkeep::Error, "Gemspec not found: #{explicit_path}" unless File.file?(explicit_path)

        return GemfileParser.parse_gemspec_file(explicit_path)
      end

      discovered = Dir.glob(File.join(base_dir, '*.gemspec')).first
      discovered ? GemfileParser.parse_gemspec_file(discovered) : nil
    end

    def load_policy(path, target_ruby)
      policy = path ? JSON.parse(File.read(path, encoding: 'UTF-8')) : {}
      policy['target_ruby'] = target_ruby if target_ruby
      policy
    end

    def emit_output(content, output_path)
      if output_path
        File.write(output_path, "#{content}\n")
      else
        @stdout.puts content
      end
    end

    def determine_exit_code(report, fail_on)
      case fail_on.to_s.downcase
      when 'none'
        EXIT_OK
      when 'warn', 'warning'
        report.summary['errors'].positive? || report.summary['warnings'].positive? ? EXIT_FINDINGS : EXIT_OK
      else
        report.summary['errors'].positive? ? EXIT_FINDINGS : EXIT_OK
      end
    end

    def print_help
      @stdout.puts <<~HELP
        gemkeep #{Gemkeep::VERSION} — Zero-dependency Ruby dependency & license auditor

        Usage:
          gemkeep audit [PATH] [options]
          gemkeep init-policy [--output FILE]
          gemkeep version
          gemkeep help

        Audit options:
          --gemfile FILE         Path to Gemfile
          --lockfile FILE        Path to Gemfile.lock
          --gemspec FILE         Path to .gemspec
          --policy FILE          Path to policy JSON file
          -f, --format FORMAT    terminal | json | markdown | spdx (default: terminal)
          -o, --output FILE      Write report to a file
          --fail-on LEVEL        error | warn | none (default: error)
          --target-ruby VERSION  Check gemspec compatibility against Ruby version
      HELP
    end
  end
end
