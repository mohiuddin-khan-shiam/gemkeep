# frozen_string_literal: true

require_relative 'test_helper'

class LockfileParserTest < Minitest::Test
  SAMPLE_LOCKFILE = <<~LOCK
    GIT
      remote: https://github.com/example/custom_gem.git
      revision: abcdef1234567890
      specs:
        custom_gem (0.4.0)
          rack (>= 2.2)

    GEM
      remote: https://rubygems.org/
      specs:
        nokogiri (1.16.7 x86_64-linux)
          racc (~> 1.4)
        rack (3.0.11)
        racc (1.8.1)

    PLATFORMS
      ruby
      x86_64-linux

    DEPENDENCIES
      custom_gem!
      nokogiri (~> 1.16)
      rack (>= 2.2, < 4.0)

    RUBY VERSION
       ruby 3.3.4p94

    BUNDLED WITH
       2.5.16
  LOCK

  def test_parses_specs_and_sources
    result = Gemkeep::LockfileParser.new.parse(SAMPLE_LOCKFILE)
    assert_equal 4, result.specs.length

    custom = result.specs.find { |s| s.name == 'custom_gem' }
    assert_equal 'git', custom.source_type
    assert_equal 'abcdef1234567890', custom.revision
    assert_equal ['rack'], custom.dependencies

    nokogiri = result.specs.find { |s| s.name == 'nokogiri' }
    assert_equal '1.16.7', nokogiri.version
    assert_equal 'x86_64-linux', nokogiri.platform
    assert_equal ['racc'], nokogiri.dependencies
  end

  def test_parses_dependencies_platforms_and_versions
    result = Gemkeep::LockfileParser.new.parse(SAMPLE_LOCKFILE)
    assert_equal %w[ruby x86_64-linux], result.platforms
    assert_equal 'ruby 3.3.4p94', result.ruby_version
    assert_equal '2.5.16', result.bundled_with

    custom_dep = result.dependencies.find { |d| d.name == 'custom_gem' }
    assert custom_dep.pinned
    rack_dep = result.dependencies.find { |d| d.name == 'rack' }
    assert_equal ['>= 2.2', '< 4.0'], rack_dep.constraints
  end

  def test_handles_empty_lockfile_and_crlf
    empty = Gemkeep::LockfileParser.new.parse('')
    assert_empty empty.specs
    assert_empty empty.dependencies

    crlf = SAMPLE_LOCKFILE.gsub("\n", "\r\n")
    parsed = Gemkeep::LockfileParser.new.parse(crlf)
    assert_equal 4, parsed.specs.length
  end
end
