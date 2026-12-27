# frozen_string_literal: true

require_relative 'test_helper'

class GemfileParserTest < Minitest::Test
  SAMPLE_GEMFILE = <<~GEMFILE
    source 'https://rubygems.org'
    ruby '3.3.4'

    gem 'rack' # bare gem declaration
    gem 'puma', '>= 0'
    gem 'faraday', '~> 2.9'
    gem 'my_git_gem', git: 'https://github.com/example/my_git_gem.git', branch: 'main'
    gem 'local_lib', path: '../local_lib'

    group :development, :test do
      gem 'minitest', '~> 5.20'
      gem 'rack', '~> 3.0'
    end
  GEMFILE

  SAMPLE_GEMSPEC = <<~GEMSPEC
    Gem::Specification.new do |spec|
      spec.name = 'demo_lib'
      spec.version = '1.2.3'
      spec.license = 'MIT'
      spec.required_ruby_version = '>= 3.2.0'
      spec.add_dependency 'faraday', '~> 2.9'
      spec.add_development_dependency 'minitest', '~> 5.20'
    end
  GEMSPEC

  def test_parses_sources_ruby_and_declarations
    result = Gemkeep::GemfileParser.new.parse(SAMPLE_GEMFILE)
    assert_equal ['https://rubygems.org'], result.sources
    assert_equal '3.3.4', result.ruby_version
    assert_equal 7, result.declarations.length

    rack_first = result.declarations[0]
    assert_equal 'rack', rack_first.name
    assert_empty rack_first.constraints

    puma = result.declarations[1]
    assert_equal ['>= 0'], puma.constraints

    git_gem = result.declarations[3]
    assert_equal 'https://github.com/example/my_git_gem.git', git_gem.options[:git]
    assert_equal 'main', git_gem.options[:branch]
    assert_nil git_gem.options[:ref]

    minitest = result.declarations[5]
    assert_equal %w[development test], minitest.groups
    assert_equal 'development', minitest.kind
  end

  def test_parses_gemspec_metadata_and_dependencies
    result = Gemkeep::GemfileParser.new.parse_gemspec(SAMPLE_GEMSPEC)
    assert_equal 'demo_lib', result.gemspec.name
    assert_equal '1.2.3', result.gemspec.version
    assert_equal ['MIT'], result.gemspec.licenses
    assert_equal '>= 3.2.0', result.gemspec.required_ruby_version
    assert_equal 2, result.declarations.length
    assert_equal 'runtime', result.declarations[0].kind
    assert_equal 'development', result.declarations[1].kind
  end
end
