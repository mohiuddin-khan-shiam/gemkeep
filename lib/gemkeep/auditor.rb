# frozen_string_literal: true

module Gemkeep
  class Auditor
    Finding = Struct.new(:rule, :severity, :gem, :message, :hint, :line, keyword_init: true)
    Report = Struct.new(:findings, :summary, :inventory, :ruby_info, :policy, keyword_init: true)

    DEFAULT_POLICY = {
      'allowed_licenses' => [],
      'denied_licenses' => %w[GPL-2.0 GPL-3.0 AGPL-3.0 GPL-2.0-only GPL-3.0-only AGPL-3.0-only],
      'gem_licenses' => {},
      'allow_git_without_ref' => false,
      'allow_path_sources' => false,
      'allow_loose_constraints' => false,
      'target_ruby' => nil,
      'ignore_gems' => [],
      'strict' => false
    }.freeze

    LOOSE_CONSTRAINT_RE = /\A(?:>=?\s*0(?:\.0)*\z|>=?\s*\d+(?:\.\d+)*\z)/
    MINIMUM_SUPPORTED_RUBY = Gem::Version.new('3.1.0')

    def initialize(policy: {})
      @policy = DEFAULT_POLICY.merge(stringify_keys(policy))
      @ignored = Array(@policy['ignore_gems']).map(&:to_s)
    end

    def audit(gemfile: nil, lockfile: nil, gemspec: nil)
      findings = []
      declarations = collect_declarations(gemfile, gemspec)
      specs = lockfile ? lockfile.specs : []

      check_duplicates(gemfile.declarations, findings) if gemfile
      declarations.each { |decl| audit_declaration(decl, findings) }
      check_lockfile_drift(gemfile, lockfile, findings) if gemfile && lockfile
      check_licenses(declarations, specs, gemspec, findings)
      ruby_info = check_ruby_compatibility(gemfile, lockfile, gemspec, findings)

      build_report(findings, declarations, specs, ruby_info)
    end

    private

    def stringify_keys(hash)
      return {} unless hash.is_a?(Hash)

      hash.each_with_object({}) { |(k, v), acc| acc[k.to_s] = v }
    end

    def collect_declarations(gemfile, gemspec)
      list = []
      list.concat(gemfile.declarations) if gemfile
      list.concat(gemspec.declarations) if gemspec
      list.reject { |decl| @ignored.include?(decl.name) }
    end

    def check_duplicates(declarations, findings)
      grouped = declarations.reject { |d| @ignored.include?(d.name) }.group_by(&:name)
      grouped.each do |name, items|
        next if items.length < 2

        lines = items.map(&:line).compact.join(', ')
        findings << Finding.new(
          rule: 'duplicate-gem',
          severity: 'warn',
          gem: name,
          message: "Gem '#{name}' declared #{items.length} times (lines: #{lines})",
          hint: 'Consolidate into a single declaration with combined groups/options.',
          line: items[1].line
        )
      end
    end

    def audit_declaration(decl, findings)
      check_source_options(decl, findings)
      check_constraints(decl, findings)
    end

    def check_source_options(decl, findings)
      opts = decl.options
      if (opts[:git] || opts[:github]) && !opts[:ref] && !opts[:tag]
        handle_unpinned_git(decl, findings)
      end

      return unless opts[:path] && !@policy['allow_path_sources']

      findings << Finding.new(
        rule: 'path-source',
        severity: 'warn',
        gem: decl.name,
        message: "Gem '#{decl.name}' uses local path source '#{opts[:path]}'",
        hint: 'Replace local path sources with a versioned gem or pinned git ref before release.',
        line: decl.line
      )
    end

    def handle_unpinned_git(decl, findings)
      return if @policy['allow_git_without_ref']

      branch_note = decl.options[:branch] ? " (tracks mutable branch '#{decl.options[:branch]}')" : ''
      findings << Finding.new(
        rule: 'unpinned-git-source',
        severity: 'error',
        gem: decl.name,
        message: "Gem '#{decl.name}' uses git source without tag: or ref:#{branch_note}",
        hint: 'Pin to an immutable commit SHA with ref: or release tag with tag:.',
        line: decl.line
      )
    end

    def check_constraints(decl, findings)
      return if @policy['allow_loose_constraints']
      return if decl.options[:git] || decl.options[:github] || decl.options[:path]

      if decl.constraints.empty?
        add_constraint_finding(decl, findings, 'unpinned-constraint', 'warn',
                               "Gem '#{decl.name}' has no version constraint",
                               'Specify a pessimistic constraint such as ~> x.y.')
        return
      end

      unbounded = decl.constraints.all? { |c| LOOSE_CONSTRAINT_RE.match?(c) }
      return unless unbounded

      add_constraint_finding(decl, findings, 'loose-constraint', 'warn',
                             "Gem '#{decl.name}' uses unbounded version constraint '#{decl.constraints.join(', ')}'",
                             'Add an upper bound or switch to ~> x.y to prevent breaking upgrades.')
    end

    def add_constraint_finding(decl, findings, rule, severity, message, hint)
      findings << Finding.new(
        rule: rule,
        severity: severity,
        gem: decl.name,
        message: message,
        hint: hint,
        line: decl.line
      )
    end

    def check_lockfile_drift(gemfile, lockfile, findings)
      locked_names = lockfile.specs.map(&:name)
      gemfile.declarations.each do |decl|
        next if @ignored.include?(decl.name) || locked_names.include?(decl.name)

        findings << Finding.new(
          rule: 'missing-from-lockfile',
          severity: 'error',
          gem: decl.name,
          message: "Gem '#{decl.name}' is declared in Gemfile but missing from Gemfile.lock",
          hint: 'Run bundle install or bundle lock to synchronize the lockfile.',
          line: decl.line
        )
      end
    end

    def check_licenses(declarations, specs, gemspec, findings)
      gem_licenses = stringify_keys(@policy['gem_licenses'])
      names = (declarations.map(&:name) + specs.map(&:name)).uniq.reject { |n| @ignored.include?(n) }
      allowed = Array(@policy['allowed_licenses']).map(&:to_s)
      denied = Array(@policy['denied_licenses']).map(&:to_s)

      names.each do |name|
        license = gem_licenses[name] || gemspec_license_for(name, gemspec)
        evaluate_license(name, license, allowed, denied, findings)
      end
    end

    def gemspec_license_for(name, gemspec)
      return nil unless gemspec&.gemspec && gemspec.gemspec.name == name

      gemspec.gemspec.licenses.first
    end

    def evaluate_license(name, license, allowed, denied, findings)
      if license.nil? || license.to_s.strip.empty?
        return unless @policy['strict']

        findings << Finding.new(
          rule: 'unknown-license',
          severity: 'warn',
          gem: name,
          message: "License for '#{name}' is not recorded in policy or gemspec",
          hint: 'Add the SPDX identifier to gem_licenses in your policy JSON.',
          line: nil
        )
        return
      end

      if denied.include?(license)
        findings << Finding.new(
          rule: 'denied-license',
          severity: 'error',
          gem: name,
          message: "Gem '#{name}' uses denied license '#{license}'",
          hint: 'Replace this dependency or request a documented license exception.',
          line: nil
        )
      elsif !allowed.empty? && !allowed.include?(license)
        findings << Finding.new(
          rule: 'unapproved-license',
          severity: 'error',
          gem: name,
          message: "Gem '#{name}' license '#{license}' is not in allowed_licenses",
          hint: "Approve '#{license}' in policy.json or swap to an approved alternative.",
          line: nil
        )
      end
    end

    def check_ruby_compatibility(gemfile, lockfile, gemspec, findings)
      info = {
        'gemfile_ruby' => gemfile&.ruby_version,
        'lockfile_ruby' => lockfile&.ruby_version,
        'gemspec_required_ruby' => gemspec&.gemspec&.required_ruby_version,
        'target_ruby' => @policy['target_ruby']
      }
      check_eol_ruby(info, findings)
      check_ruby_mismatch(info, findings)
      check_target_ruby(info, findings)
      info
    end

    def check_eol_ruby(info, findings)
      raw = info['gemfile_ruby'] || extract_version_token(info['lockfile_ruby'])
      return unless raw

      parsed = parse_version(raw)
      return unless parsed && parsed < MINIMUM_SUPPORTED_RUBY

      findings << Finding.new(
        rule: 'ruby-eol-hint',
        severity: 'warn',
        gem: 'ruby',
        message: "Declared Ruby #{parsed} is below the maintained baseline (#{MINIMUM_SUPPORTED_RUBY})",
        hint: 'Upgrade to Ruby 3.2+ or 3.3+ for active security maintenance.',
        line: nil
      )
    end

    def check_ruby_mismatch(info, findings)
      gemfile_ver = parse_version(info['gemfile_ruby'])
      lock_ver = parse_version(extract_version_token(info['lockfile_ruby']))
      return unless gemfile_ver && lock_ver
      return if gemfile_ver.segments.first(2) == lock_ver.segments.first(2)

      findings << Finding.new(
        rule: 'ruby-version-mismatch',
        severity: 'error',
        gem: 'ruby',
        message: "Gemfile Ruby (#{gemfile_ver}) differs from Gemfile.lock Ruby (#{lock_ver})",
        hint: 'Re-lock dependencies under the intended Ruby minor version.',
        line: nil
      )
    end

    def check_target_ruby(info, findings)
      target = parse_version(info['target_ruby'])
      req = info['gemspec_required_ruby']
      return unless target && req

      requirement = Gem::Requirement.new(req)
      return if requirement.satisfied_by?(target)

      findings << Finding.new(
        rule: 'ruby-target-incompatible',
        severity: 'error',
        gem: 'ruby',
        message: "Target Ruby #{target} does not satisfy gemspec required_ruby_version '#{req}'",
        hint: 'Align target_ruby with the gemspec requirement or widen compatibility.',
        line: nil
      )
    rescue ArgumentError
      nil
    end

    def extract_version_token(raw)
      return nil unless raw

      match = raw.match(/(\d+\.\d+(?:\.\d+)?)/)
      match ? match[1] : nil
    end

    def parse_version(raw)
      return nil unless raw

      token = extract_version_token(raw)
      token ? Gem::Version.new(token) : nil
    end

    def build_report(findings, declarations, specs, ruby_info)
      counts = { 'error' => 0, 'warn' => 0, 'info' => 0 }
      findings.each { |f| counts[f.severity] = counts.fetch(f.severity, 0) + 1 }
      inventory = build_inventory(declarations, specs)
      summary = {
        'status' => counts['error'].positive? ? 'fail' : 'pass',
        'declared_gems' => declarations.map(&:name).uniq.length,
        'locked_gems' => specs.length,
        'findings_total' => findings.length,
        'errors' => counts['error'],
        'warnings' => counts['warn'],
        'info' => counts['info']
      }
      Report.new(findings: findings, summary: summary, inventory: inventory, ruby_info: ruby_info, policy: @policy)
    end

    def build_inventory(declarations, specs)
      gem_licenses = stringify_keys(@policy['gem_licenses'])
      locked_map = specs.each_with_object({}) { |spec, acc| acc[spec.name] = spec }
      names = (declarations.map(&:name) + specs.map(&:name)).uniq.sort

      names.map do |name|
        spec = locked_map[name]
        {
          'name' => name,
          'version' => spec ? spec.version : 'unlocked',
          'source' => spec ? spec.source_type : 'gemfile',
          'license' => gem_licenses[name] || 'NOASSERTION'
        }
      end
    end
  end
end
