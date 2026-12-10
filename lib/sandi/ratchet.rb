# frozen_string_literal: true

require_relative "verdict"

module Sandi
  # Compares current counts against a committed baseline.
  class Ratchet
    def initialize(counters:, baseline:)
      @counters, @baseline = counters, baseline
      @counters.each(&:prepare)
    end

    def verdict = @verdict ||= build_verdict
    def summaries = counters.map(&:summary)
    def write_baseline = baseline.write(counters)

    private

    attr_reader :counters, :baseline

    def build_verdict = Verdict.new(changes)
    def changes = counters.flat_map { |counter| counter.tally.changes_from(baseline.tally(counter.name)) }
  end

  # Prints the ratchet comparison report to an output stream.
  class Reporter
    REFUSAL = "not written: that would raise the baseline. Fix what is marked worse, or add --allow-increase."

    def initialize(out:) = @out = out

    def print_changes(ratchet:, verdict:)
      out.puts(ratchet.summaries)
      out.puts(verdict.lines)
    end

    def print_closing(verdict) = out.puts(verdict.closing)
    def report_saved = out.puts("baseline written")
    def print_refusal = out.puts(REFUSAL)

    private

    attr_reader :out
  end
end
