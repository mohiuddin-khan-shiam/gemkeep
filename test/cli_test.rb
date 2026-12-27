# frozen_string_literal: true

require 'json'
require 'stringio'
require 'tmpdir'
require_relative 'test_helper'

class CLITest < Minitest::Test
  def test_version_and_help
    out = StringIO.new
    err = StringIO.new
    cli = Gemkeep::CLI.new(stdout: out, stderr: err)

    assert_equal 0, cli.run(['version'])
    assert_includes out.string, Gemkeep::VERSION
    assert_empty err.string
  end

  def test_unknown_command_returns_exit_2
    out = StringIO.new
    err = StringIO.new
    cli = Gemkeep::CLI.new(stdout: out, stderr: err)

    assert_equal 2, cli.run(['bogus'])
    assert_includes err.string, 'Unknown command'
  end

  def test_audit_exports_json_markdown_and_spdx
    Dir.mktmpdir do |dir|
      write_fixtures(dir)

      %w[json markdown spdx terminal].each do |fmt|
        out = StringIO.new
        err = StringIO.new
        code = Gemkeep::CLI.new(stdout: out, stderr: err).run([
          'audit', dir, '--policy', File.join(dir, 'policy.json'), '--format', fmt
        ])

        assert_equal 0, code, "Expected exit 0 for #{fmt}, stderr=#{err.string}"
        validate_format_output(fmt, out.string)
      end
    end
  end

  def test_init_policy_writes_json
    Dir.mktmpdir do |dir|
      dest = File.join(dir, 'generated_policy.json')
      out = StringIO.new
      err = StringIO.new
      code = Gemkeep::CLI.new(stdout: out, stderr: err).run(['init-policy', '--output', dest])

      assert_equal 0, code
      parsed = JSON.parse(File.read(dest))
      assert_includes parsed['allowed_licenses'], 'MIT'
    end
  end

  private

  def write_fixtures(dir)
    File.write(File.join(dir, 'Gemfile'), "source 'https://rubygems.org'\nruby '3.3.4'\ngem 'rack', '~> 3.0'\n")
    File.write(File.join(dir, 'Gemfile.lock'), <<~LOCK)
      GEM
        remote: https://rubygems.org/
        specs:
          rack (3.0.11)

      RUBY VERSION
         ruby 3.3.4p94
    LOCK
    File.write(File.join(dir, 'policy.json'), JSON.generate({
      'allowed_licenses' => ['MIT'],
      'gem_licenses' => { 'rack' => 'MIT' }
    }))
  end

  def validate_format_output(fmt, text)
    case fmt
    when 'json'
      parsed = JSON.parse(text)
      assert_equal 'pass', parsed['summary']['status']
    when 'spdx'
      parsed = JSON.parse(text)
      assert_equal 'SPDX-2.3', parsed['spdxVersion']
      assert_equal 1, parsed['packages'].length
    when 'markdown'
      assert_includes text, '# gemkeep Audit Report'
    else
      assert_includes text, 'gemkeep audit report'
    end
  end
end
