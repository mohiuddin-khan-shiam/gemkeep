# frozen_string_literal: true

require_relative 'test_helper'

class AuditorTest < Minitest::Test
  def test_flags_policy_and_constraint_issues
    gemfile = Gemkeep::GemfileParser.new.parse(<<~GEMFILE)
      source 'https://rubygems.org'
      ruby '3.0.6'
      gem 'rack'
      gem 'puma', '>= 0'
      gem 'rack', '~> 3.0'
      gem 'custom_git', git: 'https://github.com/example/custom.git', branch: 'main'
      gem 'local_dep', path: '../local_dep'
      gem 'gpl_pkg', '~> 1.0'
      gem 'missing_lock', '~> 1.0'
    GEMFILE

    lockfile = Gemkeep::LockfileParser.new.parse(<<~LOCK)
      GEM
        remote: https://rubygems.org/
        specs:
          gpl_pkg (1.0.2)
          local_dep (0.1.0)
          puma (6.4.2)
          rack (3.0.11)
          custom_git (0.2.0)

      RUBY VERSION
         ruby 3.3.4p94
    LOCK

    policy = {
      'allowed_licenses' => %w[MIT Apache-2.0],
      'denied_licenses' => %w[GPL-3.0],
      'gem_licenses' => { 'rack' => 'MIT', 'gpl_pkg' => 'GPL-3.0', 'puma' => 'BSD-3-Clause' }
    }

    report = Gemkeep::Auditor.new(policy: policy).audit(gemfile: gemfile, lockfile: lockfile)
    rules = report.findings.map(&:rule)

    assert_equal 'fail', report.summary['status']
    assert_includes rules, 'duplicate-gem'
    assert_includes rules, 'unpinned-constraint'
    assert_includes rules, 'loose-constraint'
    assert_includes rules, 'unpinned-git-source'
    assert_includes rules, 'path-source'
    assert_includes rules, 'denied-license'
    assert_includes rules, 'unapproved-license'
    assert_includes rules, 'missing-from-lockfile'
    assert_includes rules, 'ruby-eol-hint'
    assert_includes rules, 'ruby-version-mismatch'
  end

  def test_passes_clean_gemfile_and_lockfile
    gemfile = Gemkeep::GemfileParser.new.parse(<<~GEMFILE)
      source 'https://rubygems.org'
      ruby '3.3.4'
      gem 'rack', '~> 3.0'
      gem 'pinned_git', git: 'https://github.com/example/pinned.git', ref: 'deadbeef'
    GEMFILE

    lockfile = Gemkeep::LockfileParser.new.parse(<<~LOCK)
      GEM
        remote: https://rubygems.org/
        specs:
          pinned_git (0.1.0)
          rack (3.0.11)

      RUBY VERSION
         ruby 3.3.4p94
    LOCK

    policy = {
      'allowed_licenses' => %w[MIT],
      'gem_licenses' => { 'rack' => 'MIT', 'pinned_git' => 'MIT' },
      'strict' => true
    }

    report = Gemkeep::Auditor.new(policy: policy).audit(gemfile: gemfile, lockfile: lockfile)
    assert_equal 'pass', report.summary['status']
    assert_empty report.findings
  end
end
