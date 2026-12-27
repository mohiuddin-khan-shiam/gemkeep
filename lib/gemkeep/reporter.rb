# frozen_string_literal: true

require 'json'
require 'time'

module Gemkeep
  class Reporter
    def render(report, format: 'terminal')
      case format.to_s.downcase
      when 'terminal', 'table'
        render_terminal(report)
      when 'json'
        render_json(report)
      when 'markdown', 'md'
        render_markdown(report)
      when 'spdx', 'sbom'
        render_spdx(report)
      else
        raise Gemkeep::Error, "Unsupported report format '#{format}'. Use terminal, json, markdown, or spdx."
      end
    end

    def render_terminal(report)
      lines = []
      lines << "gemkeep audit report — status: #{report.summary['status'].upcase}"
      lines << "Declared: #{report.summary['declared_gems']} | Locked: #{report.summary['locked_gems']} | " \
               "Errors: #{report.summary['errors']} | Warnings: #{report.summary['warnings']}"
      lines << ''

      if report.findings.empty?
        lines << 'No policy findings detected.'
        return lines.join("\n")
      end

      lines << format('%-8s %-24s %-22s %s', 'SEV', 'RULE', 'GEM', 'MESSAGE')
      lines << ('-' * 96)
      report.findings.each do |f|
        lines << format('%-8s %-24s %-22s %s', f.severity.upcase, f.rule, f.gem, f.message)
      end
      lines.join("\n")
    end

    def render_json(report)
      payload = {
        'tool' => 'gemkeep',
        'version' => Gemkeep::VERSION,
        'summary' => report.summary,
        'ruby' => report.ruby_info,
        'findings' => report.findings.map(&:to_h),
        'inventory' => report.inventory
      }
      JSON.pretty_generate(payload)
    end

    def render_markdown(report)
      lines = []
      lines << '# gemkeep Audit Report'
      lines << ''
      lines << "- **Status:** `#{report.summary['status'].upcase}`"
      lines << "- **Declared gems:** #{report.summary['declared_gems']}"
      lines << "- **Locked gems:** #{report.summary['locked_gems']}"
      lines << "- **Errors:** #{report.summary['errors']}"
      lines << "- **Warnings:** #{report.summary['warnings']}"
      lines << ''

      if report.findings.empty?
        lines << 'No policy findings detected.'
        return lines.join("\n")
      end

      lines << '| Severity | Rule | Gem | Message | Hint |'
      lines << '| --- | --- | --- | --- | --- |'
      report.findings.each do |f|
        lines << "| #{f.severity.upcase} | `#{f.rule}` | `#{f.gem}` | #{escape_md(f.message)} | #{escape_md(f.hint)} |"
      end
      lines.join("\n")
    end

    def render_spdx(report, name: 'ruby-project', timestamp: Time.now.utc.iso8601)
      packages = report.inventory.map { |item| spdx_package(item) }
      relationships = packages.map do |pkg|
        {
          'spdxElementId' => 'SPDXRef-DOCUMENT',
          'relationshipType' => 'DESCRIBES',
          'relatedSpdxElement' => pkg['SPDXID']
        }
      end

      doc = {
        'spdxVersion' => 'SPDX-2.3',
        'dataLicense' => 'CC0-1.0',
        'SPDXID' => 'SPDXRef-DOCUMENT',
        'name' => name,
        'documentNamespace' => "https://example.invalid/spdx/#{name}/#{Gemkeep::VERSION}",
        'creationInfo' => {
          'created' => timestamp,
          'creators' => ["Tool: gemkeep-#{Gemkeep::VERSION}"]
        },
        'packages' => packages,
        'relationships' => relationships
      }
      JSON.pretty_generate(doc)
    end

    private

    def spdx_package(item)
      safe_id = item['name'].gsub(/[^A-Za-z0-9.-]/, '-')
      version = item['version']
      license = item['license'] || 'NOASSERTION'
      {
        'name' => item['name'],
        'SPDXID' => "SPDXRef-Gem-#{safe_id}",
        'versionInfo' => version,
        'downloadLocation' => 'NOASSERTION',
        'filesAnalyzed' => false,
        'licenseConcluded' => license,
        'licenseDeclared' => license,
        'externalRefs' => [
          {
            'referenceCategory' => 'PACKAGE-MANAGER',
            'referenceType' => 'purl',
            'referenceLocator' => "pkg:gem/#{item['name']}@#{version}"
          }
        ]
      }
    end

    def escape_md(text)
      text.to_s.gsub('|', '\\|')
    end
  end
end
