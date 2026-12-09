# frozen_string_literal: true

require_relative "tally"

module Sandi
  # Opt-in deterministic rules from Sandi Metz's books, counted with Prism in the same ratchet as the four core rules.
  class Rules
    NAME = "rules"

    def initialize(rules, places, baseline:)
      @rules, @places, @baseline = rules, places, baseline
    end

    def name = NAME
    def description = "#{@rules.map(&:name).join(", ")} read with Prism"
    def tally = @tally ||= Tally.new(findings.map(&:counts_against).tally)
    def summary = [counts, *pointers]

    def problems(path)
      found = findings.select { |finding| finding.file == path }
      found.sort_by { |finding| [finding.line, finding.rule] }.map(&:problem)
    end

    private

    def findings = @findings ||= @places.sources.flat_map { |source| findings_in(source) }
    def findings_in(source) = @rules.flat_map { |rule| rule.findings(source) }
    def counts = "#{NAME}: #{tally.summary(@places.sources.size)}"

    def pointers
      risen = tally.changes_from(@baseline).select(&:worse?).map { |change| [change.file, change.name] }
      findings.select { |finding| risen.include?(finding.counts_against) }.map(&:pointer).uniq.sort
    end
  end
end
