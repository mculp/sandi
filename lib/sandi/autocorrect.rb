# frozen_string_literal: true

require_relative "repair"

module Sandi
  # Asks code models to rewrite each file that counts against a rule, and keeps a rewrite only if Checks lets it
  # through. Each file is a Repair; this goes through them and says how many came out clean and what asking cost.
  class Autocorrect
    # Formats the summary line across a batch of completed repairs.
    class Summary
      def initialize(repairs) = @repairs = repairs

      def to_s
        clean, partly = repairs.count(&:clean?), repairs.count(&:partly?)
        fixed = "autocorrect: fixed #{clean} of #{repairs.size} files"
        partly.positive? ? "#{fixed}, partly fixed #{partly}" : fixed
      end

      private

      attr_reader :repairs
    end

    def initialize(rewriters:, checks:, out:, store: nil)
      @rewriters, @checks, @out, @store = rewriters, checks, out, store
      @out.sync = true
    end

    def call
      paths = checks.offending
      return out.puts("autocorrect: no file counts against a rule") if paths.empty?
      report(repair_all(paths))
    end

    private

    attr_reader :rewriters, :checks, :out, :store

    def repair_all(paths) = paths.map { |path| run_repair(path) }

    def run_repair(path)
      repair = build_repair(path)
      repair.call(rewriters)
      repair
    end

    def build_repair(path) = Repair.new(path: path, store: store, checks: checks, out: out)
    def report(repairs) = out.puts(build_summary(repairs).to_s, *usage_reports)
    def usage_reports = rewriters.select(&:asked?).map(&:report)
    def build_summary(repairs) = Summary.new(repairs)
  end
end
