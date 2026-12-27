# frozen_string_literal: true

require_relative 'lib/gemkeep/version'

Gem::Specification.new do |spec|
  spec.name = 'gemkeep'
  spec.version = Gemkeep::VERSION
  spec.authors = ['S. M. Mohiuddin Khan Shiam']
  spec.email = ['maintainers@example.invalid']

  spec.summary = 'Zero-runtime-dependency Gemfile, Gemfile.lock, and gemspec policy auditor'
  spec.description = <<~DESC
    gemkeep audits Ruby Gemfile, Gemfile.lock, and .gemspec files for license policy
    violations, loose or unpinned version constraints, unpinned git/path sources,
    duplicate declarations, and Ruby-version compatibility hints. Exports terminal
    tables, JSON, Markdown, and SPDX-lite SBOM reports with zero runtime dependencies.
  DESC
  spec.homepage = 'https://github.com/example/gemkeep'
  spec.license = 'MIT'
  spec.required_ruby_version = '>= 3.2.0'

  spec.metadata['homepage_uri'] = spec.homepage
  spec.metadata['source_code_uri'] = spec.homepage
  spec.metadata['changelog_uri'] = "#{spec.homepage}/blob/main/CHANGELOG.md"
  spec.metadata['rubygems_mfa_required'] = 'true'

  spec.files = Dir.glob('{lib,exe}/**/*').select { |path| File.file?(path) } +
               %w[LICENSE README.md CHANGELOG.md]
  spec.bindir = 'exe'
  spec.executables = ['gemkeep']
  spec.require_paths = ['lib']

  spec.add_development_dependency 'minitest', '~> 5.20'
  spec.add_development_dependency 'rake', '~> 13.1'
  spec.add_development_dependency 'rubocop', '~> 1.65'
end
