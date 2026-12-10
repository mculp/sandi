# frozen_string_literal: true

require_relative "tally"

module Sandi
  # Opt-in deterministic rules from Sandi Metz's books, counted with Prism in the same ratchet as the four core rules.
  class Rules
    NAME = "rules"

    def initialize(rules:, places:, baseline:, tally_class: Tally)
      @rules, @places, @baseline, @tally_class = rules, places, baseline, tally_class
    end

    def name = NAME
    def prepare = nil
    def description = "#{rules.map(&:name).join(", ")} read with Prism"
    def tally = @tally ||= build_tally
    def summary = [counts] + pointers

    def problems(path)
      found = findings.select { |finding| finding.file == path }
      found.sort_by { |finding| [finding.line, finding.rule] }.map(&:problem)
    end

    private

    attr_reader :rules, :places, :baseline, :tally_class

    def build_tally = tally_class.new(findings.map(&:counts_against).tally)

    def findings = @findings ||= rules.flat_map { |rule| rule.findings_in(places.sources) }
    def counts = "#{NAME}: #{tally.summary(places.sources.size)}"

    def pointers
      risen = tally.changes_from(baseline).select(&:worse?).map { |change| [change.file, change.name] }
      findings.select { |finding| risen.include?(finding.counts_against) }.map(&:pointer).uniq.sort
    end
  end
end
